// A pretend graphics card, for running the real Hyprland where there is none
// (see run.sh): preloaded into it, and drawn by the CPU (Mesa's llvmpipe).
//  - Aquamarine (Hyprland's screens and buffers): only its "headless" backend,
//    with buffers that are OpenGL textures instead of memory of a card
//  - EGL: Mesa's software device answers for the card
//  - It says it can share pictures with apps, and has a number, as every real
//    card does: the shell only copies windows' pictures (for the overview, the
//    previews over the panel and the minimize animation) if Hyprland offers
//    that. It has no card to share with, so it gets them through memory.
// SCREENS: names of the screens to make ("DP-1" if not set)
// SOFTGPU_DEBUG: say what is asked for
// FRAMES_LOG: a file for a line each time something is drawn on a screen: its
//   name, how much of it was drawn (1 is all of it), and where
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <set>
#include <sstream>
#include <string>
#include <tuple>
#include <vector>
#include <drm_fourcc.h>
#include <xf86drm.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl32.h>
#include <dlfcn.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>
#include <hyprutils/memory/SharedPtr.hpp>
#include <hyprutils/memory/WeakPtr.hpp>
#include <hyprutils/signal/Signal.hpp>
#include <hyprutils/math/Vector2D.hpp>
#include <hyprutils/math/Region.hpp>
#include <hyprutils/os/FileDescriptor.hpp>
#include <hyprutils/cli/Logger.hpp>
#define private public
#include <aquamarine/backend/Backend.hpp>
#include <aquamarine/backend/Headless.hpp>
#undef private

using namespace Hyprutils::Memory;
#define SP CSharedPointer
#define WP CWeakPointer

static bool talk() {
    static const bool ON = getenv("SOFTGPU_DEBUG");
    return ON;
}
#define SAY(...) do { if (talk()) { fprintf(stderr, "[softgpu] " __VA_ARGS__); fputc('\n', stderr); } } while (0)

template <typename T>
static T next(const char* name) {
    return reinterpret_cast<T>(dlsym(RTLD_NEXT, name));
}

// The card's device file -------------------------------------------------------

static const dev_t g_number           = makedev(226, 0);
static char      g_node[]             = "/dev/dri/pretend";
static char*     g_nodes[DRM_NODE_MAX] = {g_node};
static drmDevice g_device;

extern "C" int drmGetDevice(int fd, drmDevicePtr* device) {
    if (fd >= 0)
        return next<int (*)(int, drmDevicePtr*)>("drmGetDevice")(fd, device);
    g_device                 = {};
    g_device.nodes           = g_nodes;
    g_device.available_nodes = 1 << DRM_NODE_PRIMARY;
    *device                  = &g_device;
    return 0;
}

extern "C" int drmGetDeviceFromDevId(dev_t number, uint32_t flags, drmDevicePtr* device) {
    if (number == g_number)
        return drmGetDevice(-1, device);
    return next<int (*)(dev_t, uint32_t, drmDevicePtr*)>("drmGetDeviceFromDevId")(number, flags, device);
}

// (Hyprland looks up the card's number in its file, and there is none)
extern "C" int fstat(int fd, struct stat* st) noexcept {
    if (fd >= 0)
        return next<int (*)(int, struct stat*)>("fstat")(fd, st);
    *st         = {};
    st->st_mode = S_IFCHR;
    st->st_rdev = g_number;
    return 0;
}

extern "C" void drmFreeDevice(drmDevicePtr* device) {
    if (*device == &g_device)
        *device = nullptr;
    else
        next<void (*)(drmDevicePtr*)>("drmFreeDevice")(device);
}

// Buffers: a file stands for each (Hyprland passes its number on to EGL), and
// a texture holds the picture ----------------------------------------------------

struct SPicture {
    int         w = 0, h = 0;
    GLuint      texture = 0;
    EGLImageKHR image   = EGL_NO_IMAGE_KHR;
};
// (never taken down: Hyprland's last buffers go after this library's own things)
static auto& g_pictures = *new std::map<ino_t, SPicture>;
static auto& g_images   = *new std::set<EGLImageKHR>;

static ino_t inodeOf(int fd) {
    struct stat st {};
    return fstat(fd, &st) == 0 ? st.st_ino : 0;
}

class CSoftBuffer : public Aquamarine::IBuffer {
  public:
    CSoftBuffer(const Hyprutils::Math::Vector2D& size_, uint32_t format_) : m_format(format_) {
        size = size_;
        m_fd = memfd_create("softgpu", MFD_CLOEXEC);
        if (ftruncate(m_fd, 4096) != 0)
            perror("ftruncate");
        SPicture p;
        p.w = size.x, p.h = size.y;
        g_pictures[inodeOf(m_fd)] = p;
        SAY("new buffer %dx%d format %.4s", p.w, p.h, reinterpret_cast<const char*>(&m_format));
    }
    virtual ~CSoftBuffer() {
        events.destroy.emit();
        // (its texture goes with Hyprland: few are ever made)
        g_pictures.erase(inodeOf(m_fd));
        close(m_fd);
    }
    virtual Aquamarine::eBufferCapability caps() {
        return Aquamarine::BUFFER_CAPABILITY_NONE;
    }
    virtual Aquamarine::eBufferType type() {
        return Aquamarine::BUFFER_TYPE_DMABUF;
    }
    virtual void update(const Hyprutils::Math::CRegion&) {}
    virtual bool isSynchronous() {
        return false;
    }
    virtual bool good() {
        return true;
    }
    virtual Aquamarine::SDMABUFAttrs dmabuf() {
        Aquamarine::SDMABUFAttrs a;
        a.success    = true;
        a.size       = size;
        a.format     = m_format;
        a.modifier   = DRM_FORMAT_MOD_INVALID;
        a.planes     = 1;
        a.strides[0] = static_cast<uint32_t>(size.x) * 4;
        a.fds[0]     = m_fd;
        return a;
    }

  private:
    int      m_fd = -1;
    uint32_t m_format;
};

class CSoftAllocator : public Aquamarine::IAllocator {
  public:
    explicit CSoftAllocator(WP<Aquamarine::CBackend> b) : m_backend(b) {}
    virtual SP<Aquamarine::IBuffer> acquire(const Aquamarine::SAllocatorBufferParams& p, SP<Aquamarine::CSwapchain>) {
        if (p.size.x < 1 || p.size.y < 1)
            return nullptr;
        return SP<Aquamarine::IBuffer>(new CSoftBuffer(p.size, p.format == DRM_FORMAT_INVALID ? DRM_FORMAT_XRGB8888 : p.format));
    }
    virtual SP<Aquamarine::CBackend> getBackend() {
        return m_backend.lock();
    }
    virtual int drmFD() {
        return -1;
    }
    virtual Aquamarine::eAllocatorType type() {
        return Aquamarine::AQ_ALLOCATOR_TYPE_GBM;
    }

  private:
    WP<Aquamarine::CBackend> m_backend;
};

// Aquamarine starts with the headless backend alone
bool Aquamarine::CBackend::start() {
    std::erase_if(implementations, [](const auto& i) { return i->type() != AQ_BACKEND_HEADLESS; });
    if (implementations.empty() || !implementations.front()->start()) {
        fprintf(stderr, "[softgpu] no headless backend\n");
        return false;
    }
    primaryAllocator = SP<IAllocator>(new CSoftAllocator(self));
    ready            = true;
    for (const auto& i : implementations)
        i->onReady();
    const char*       names = getenv("SCREENS");
    std::stringstream list(names ? names : "DP-1");
    for (std::string name; list >> name;)
        implementations.front()->createOutput(name);
    SAY("started");
    return true;
}

// EGL --------------------------------------------------------------------------

static PFNEGLQUERYDEVICESTRINGEXTPROC g_queryDeviceString;
static PFNEGLCREATEIMAGEKHRPROC       g_createImage;
static PFNEGLDESTROYIMAGEKHRPROC      g_destroyImage;

extern "C" const char* eglQueryString(EGLDisplay display, EGLint name) {
    const char* is = next<const char* (*)(EGLDisplay, EGLint)>("eglQueryString")(display, name);
    if (!is || name != EGL_EXTENSIONS || display == EGL_NO_DISPLAY)
        return is;
    static auto& all = *new std::map<EGLDisplay, std::string>;
    return (all[display] = std::string(is) + " EGL_EXT_image_dma_buf_import").c_str();
}

bool Aquamarine::CHeadlessOutput::commit() {
    static const auto REAL = next<bool (*)(CHeadlessOutput*)>("_ZN10Aquamarine15CHeadlessOutput6commitEv");
    static FILE*      log  = getenv("FRAMES_LOG") ? fopen(getenv("FRAMES_LOG"), "w") : nullptr;
    if (log) {
        const auto& S    = state->state();
        const auto  SIZE = S.mode ? S.mode->pixelSize : S.customMode ? S.customMode->pixelSize : Hyprutils::Math::Vector2D{};
        auto        part = S.damage;
        part.intersect(0, 0, SIZE.x, SIZE.y);
        double area = 0;
        for (const auto& r : part.getRects())
            area += double(r.x2 - r.x1) * (r.y2 - r.y1);
        if (area > 0) {
            const auto BOX = part.getExtents();
            fprintf(log, "%s %.4f %.0f,%.0f+%.0fx%.0f\n", name.c_str(), area / (SIZE.x * SIZE.y), BOX.x, BOX.y, BOX.w, BOX.h);
            fflush(log);
        }
    }
    return REAL(this);
}

static const char* softQueryDeviceString(EGLDeviceEXT device, EGLint name) {
    if (name == EGL_DRM_DEVICE_FILE_EXT)
        return g_node;
    return g_queryDeviceString(device, name);
}

static EGLImageKHR softCreateImage(EGLDisplay display, EGLContext context, EGLenum target, EGLClientBuffer buffer, const EGLint* attribs) {
    if (target != EGL_LINUX_DMA_BUF_EXT)
        return g_createImage(display, context, target, buffer, attribs);
    int fd = -1;
    for (const EGLint* a = attribs; a && *a != EGL_NONE; a += 2) {
        if (*a == EGL_DMA_BUF_PLANE0_FD_EXT)
            fd = a[1];
    }
    const auto IT = g_pictures.find(inodeOf(fd));
    if (IT == g_pictures.end()) {
        SAY("an image of a buffer that isn't ours (%d)", fd);
        return EGL_NO_IMAGE_KHR;
    }
    auto& p = IT->second;
    if (p.image == EGL_NO_IMAGE_KHR) {
        GLint before = 0;
        glGetIntegerv(GL_TEXTURE_BINDING_2D, &before);
        glGenTextures(1, &p.texture);
        glBindTexture(GL_TEXTURE_2D, p.texture);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, p.w, p.h, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
        glBindTexture(GL_TEXTURE_2D, before);
        const EGLint KEEP[] = {EGL_IMAGE_PRESERVED_KHR, EGL_TRUE, EGL_NONE};
        p.image             = g_createImage(display, eglGetCurrentContext(), EGL_GL_TEXTURE_2D_KHR, reinterpret_cast<EGLClientBuffer>(static_cast<uintptr_t>(p.texture)), KEEP);
        SAY("image for %dx%d: %p (EGL error 0x%x, GL error 0x%x)", p.w, p.h, p.image, p.image ? 0 : eglGetError(), glGetError());
        g_images.insert(p.image);
    }
    return p.image;
}

static EGLBoolean softDestroyImage(EGLDisplay display, EGLImageKHR image) {
    if (g_images.contains(image))
        return EGL_TRUE; // asked for again later: kept
    return g_destroyImage(display, image);
}

extern "C" __eglMustCastToProperFunctionPointerType eglGetProcAddress(const char* name) {
    static const auto REAL = next<__eglMustCastToProperFunctionPointerType (*)(const char*)>("eglGetProcAddress");
    const auto        PROC = REAL(name);
    if (!PROC)
        return PROC;
    if (!strcmp(name, "eglQueryDeviceStringEXT")) {
        g_queryDeviceString = reinterpret_cast<PFNEGLQUERYDEVICESTRINGEXTPROC>(PROC);
        return reinterpret_cast<__eglMustCastToProperFunctionPointerType>(softQueryDeviceString);
    }
    if (!strcmp(name, "eglCreateImageKHR")) {
        g_createImage = reinterpret_cast<PFNEGLCREATEIMAGEKHRPROC>(PROC);
        return reinterpret_cast<__eglMustCastToProperFunctionPointerType>(softCreateImage);
    }
    if (!strcmp(name, "eglDestroyImageKHR")) {
        g_destroyImage = reinterpret_cast<PFNEGLDESTROYIMAGEKHRPROC>(PROC);
        return reinterpret_cast<__eglMustCastToProperFunctionPointerType>(softDestroyImage);
    }
    return PROC;
}
