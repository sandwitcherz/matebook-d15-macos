// WebcamD15 : image de la webcam interne 13D3:56F9 (ov9734, UVC 1.5) sous macOS Tahoe.
//
// macOS demande les reglages video (VS_PROBE / VS_COMMIT, GET_*) avec la
// longueur UVC 1.1. Cette camera repond toujours avec les 48 octets de l'UVC 1.5 :
// le controleur USB signale un debordement (babble) et le flux ne demarre pas.
// On demande donc 48 octets dans un tampon a nous et on ne rend a macOS que la
// longueur qu'il avait demandee. Toute autre requete USB passe sans changement.
//
// Methode reprise de UVCProbeFix, BSD 3-Clause, (c) 2026 DNMTechLabs, et de son
// adaptation ov9734 par 52lsrj-crypto. Voir LICENSE-UVCProbeFix.txt.
#include <Headers/plugin_start.hpp>
#include <Headers/kern_api.hpp>
#include <Headers/kern_patcher.hpp>
#include <Headers/kern_util.hpp>
#include <IOKit/IOLib.h>
#include <IOKit/IOService.h>
#include <IOKit/IOMemoryDescriptor.h>
#include <string.h>

namespace {

constexpr uint32_t kVendor  = 0x13D3;
constexpr uint32_t kProduct = 0x56F9;
constexpr uint16_t kProbe15 = 48;   // taille PROBE/COMMIT en UVC 1.5

struct __attribute__((packed)) DeviceRequest {
    uint8_t  bmRequestType, bRequest;
    uint16_t wValue, wIndex, wLength;
};
static_assert(sizeof(DeviceRequest) == 8, "requete USB : 8 octets");

using RequestFn = IOReturn (*)(IOService *, IOService *, DeviceRequest &, void *,
                               IOMemoryDescriptor *, uint32_t &, void *, uint32_t);
RequestFn original {nullptr};
bool routed {false};
uint32_t seen {0}, fixed {0}, failed {0};

const char kSymbol[] =
    "__ZN15IOUSBHostDevice21internalDeviceRequestEP9IOServiceRN11StandardUSB13DeviceRequestEPvP18IOMemoryDescriptorRjP19IOUSBHostCompletionj";
const char *kPaths[] = {
    "/System/Library/Extensions/IOUSBHostFamily.kext/Contents/MacOS/IOUSBHostFamily"
};
KernelPatcher::KextInfo hostInfo {
    "com.apple.iokit.IOUSBHostFamily", kPaths, arrsize(kPaths), {true}, {},
    KernelPatcher::KextInfo::Unloaded
};

// Etat lisible depuis macOS : ioreg -c IOResources -d 2 -l | grep webcamd15
void mark(const char *key, uint64_t value) {
    if (auto res = IOService::getResourceService())
        res->setProperty(key, value, 64);
}

bool isOurCamera(IOService *device) {
    auto v = OSDynamicCast(OSNumber, device->getProperty("idVendor"));
    auto p = OSDynamicCast(OSNumber, device->getProperty("idProduct"));
    return v && p && v->unsigned32BitValue() == kVendor && p->unsigned32BitValue() == kProduct;
}

IOReturn hook(IOService *device, IOService *client, DeviceRequest &request, void *raw,
              IOMemoryDescriptor *descriptor, uint32_t &transferred, void *completion,
              uint32_t timeout) {
    // Rejet immediat de tout ce qui n'est pas une lecture PROBE/COMMIT trop courte
    // (GET_CUR, GET_MIN, GET_MAX, GET_DEF : meme structure de 48 octets).
    const uint8_t rq = request.bRequest;
    if (request.bmRequestType != 0xA1 ||
        (rq != 0x81 && rq != 0x82 && rq != 0x83 && rq != 0x87) ||
        (request.wValue != 0x0100 && request.wValue != 0x0200) ||
        request.wLength == 0 || request.wLength >= kProbe15 ||
        device == nullptr || !isOurCamera(device))
        return original(device, client, request, raw, descriptor, transferred, completion, timeout);

    const uint16_t wanted = request.wLength;
    mark("webcamd15-vues", ++seen);
    mark("webcamd15-longueur", wanted);
    mark("webcamd15-forme", (raw ? 1 : 0) | (descriptor ? 2 : 0) | (completion ? 4 : 0));

    // Uniquement les requetes synchrones avec un seul tampon assez grand.
    const bool usable = completion == nullptr && (raw != nullptr) != (descriptor != nullptr) &&
                        (descriptor == nullptr || descriptor->getLength() >= wanted);
    if (!usable)
        return original(device, client, request, raw, descriptor, transferred, completion, timeout);

    auto *buffer = static_cast<uint8_t *>(IOMalloc(kProbe15));
    if (buffer == nullptr)
        return original(device, client, request, raw, descriptor, transferred, completion, timeout);
    bzero(buffer, kProbe15);

    DeviceRequest longer = request;
    longer.wLength = kProbe15;
    uint32_t actual = 0;
    const IOReturn result = original(device, client, longer, buffer, nullptr, actual, nullptr, timeout);
    mark("webcamd15-resultat", static_cast<uint32_t>(result));
    mark("webcamd15-recus", actual);

    bool delivered = false;
    const uint32_t copied = actual < wanted ? actual : wanted;
    if (result == kIOReturnSuccess && actual > 0 && actual <= kProbe15) {
        if (raw != nullptr) {
            memcpy(raw, buffer, copied);
            delivered = true;
        } else if (descriptor->prepare(kIODirectionIn) == kIOReturnSuccess) {
            // writeBytes exige un tampon verrouille en memoire : prepare d'abord.
            delivered = descriptor->writeBytes(0, buffer, copied) == copied;
            descriptor->complete(kIODirectionIn);
        }
    }
    IOFree(buffer, kProbe15);

    if (delivered) {
        transferred = copied;
        mark("webcamd15-corrigees", ++fixed);
        return kIOReturnSuccess;
    }
    // En cas d'echec : comportement d'origine de macOS, sans image mais sans danger.
    mark("webcamd15-echecs", ++failed);
    return original(device, client, request, raw, descriptor, transferred, completion, timeout);
}

void kextLoaded(void *, KernelPatcher &patcher, size_t index, mach_vm_address_t slide, size_t size) {
    if (routed || hostInfo.loadIndex != index || size == 0) return;
    const auto target = patcher.solveSymbol(index, kSymbol, slide, size, false);
    if (target == 0) {
        patcher.clearError();
        mark("webcamd15-etat", 2);          // fonction introuvable
        return;
    }
    const auto *p = reinterpret_cast<const uint8_t *>(target);
    if (p[0] != 0x55 || p[1] != 0x48 || p[2] != 0x89 || p[3] != 0xE5) {
        mark("webcamd15-etat", 3);          // debut de fonction inattendu
        return;
    }
    KernelPatcher::RouteRequest route {kSymbol, hook, original};
    if (!patcher.routeMultiple(index, &route, 1, slide, size, true, false) || original == nullptr) {
        patcher.clearError();
        mark("webcamd15-etat", 4);          // detournement refuse
        return;
    }
    routed = true;
    mark("webcamd15-etat", 1);              // actif
}

void pluginStart() {
    if (lilu.onKextLoad(&hostInfo, 1, kextLoaded, nullptr) != LiluAPI::Error::NoError)
        SYSLOG("webcam", "enregistrement refuse par Lilu");
}

const char *argOff[]   {"-webcamoff"};
const char *argDebug[] {"-webcamdbg"};
const char *argBeta[]  {"-webcambeta"};

} // namespace

PluginConfiguration ADDPR(config) {
    xStringify(PRODUCT_NAME), parseModuleVersion(xStringify(MODULE_VERSION)),
    LiluAPI::AllowNormal,
    argOff, arrsize(argOff), argDebug, arrsize(argDebug), argBeta, arrsize(argBeta),
    KernelVersion::Tahoe, KernelVersion::Tahoe, pluginStart
};
