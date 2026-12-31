// Vulkan 1.3 backend. Deliberately small: every draw is one full-target or
// viewport-sized triangle with up to 8 textures and a block of floats. The Blood
// side decides the passes.
#ifdef _WIN32
#define VK_USE_PLATFORM_WIN32_KHR
#endif
#define VK_NO_PROTOTYPES
#include "internal.h"
#include <vulkan/vulkan.h>
#include <algorithm>
#include <condition_variable>
#include <deque>
#include <map>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

#define GLOBAL_FNS(X) X(vkCreateInstance) X(vkEnumerateInstanceVersion)
#define INSTANCE_FNS(X) \
    X(vkDestroyInstance) X(vkEnumeratePhysicalDevices) X(vkGetPhysicalDeviceProperties) \
    X(vkGetPhysicalDeviceFeatures2) X(vkGetPhysicalDeviceQueueFamilyProperties) \
    X(vkGetPhysicalDeviceMemoryProperties) X(vkEnumerateDeviceExtensionProperties) \
    X(vkCreateDevice) X(vkGetDeviceProcAddr) X(vkDestroySurfaceKHR) \
    X(vkGetPhysicalDeviceSurfaceSupportKHR) X(vkGetPhysicalDeviceSurfaceCapabilitiesKHR) \
    X(vkGetPhysicalDeviceSurfaceFormatsKHR) X(vkGetPhysicalDeviceSurfacePresentModesKHR)
#define DEVICE_FNS(X) \
    X(vkDestroyDevice) X(vkGetDeviceQueue) X(vkDeviceWaitIdle) X(vkCreateSwapchainKHR) \
    X(vkDestroySwapchainKHR) X(vkGetSwapchainImagesKHR) X(vkAcquireNextImageKHR) X(vkQueuePresentKHR) \
    X(vkCreateImage) X(vkDestroyImage) X(vkGetImageMemoryRequirements) X(vkBindImageMemory) \
    X(vkCreateImageView) X(vkDestroyImageView) X(vkCreateBuffer) X(vkDestroyBuffer) \
    X(vkGetBufferMemoryRequirements) X(vkBindBufferMemory) X(vkAllocateMemory) X(vkFreeMemory) \
    X(vkMapMemory) X(vkCreateSampler) X(vkDestroySampler) X(vkCreateDescriptorSetLayout) \
    X(vkDestroyDescriptorSetLayout) X(vkCreatePipelineLayout) X(vkDestroyPipelineLayout) \
    X(vkCreateDescriptorPool) X(vkDestroyDescriptorPool) X(vkResetDescriptorPool) \
    X(vkAllocateDescriptorSets) X(vkUpdateDescriptorSets) X(vkCreateShaderModule) \
    X(vkDestroyShaderModule) X(vkCreateGraphicsPipelines) X(vkDestroyPipeline) X(vkCreateCommandPool) \
    X(vkDestroyCommandPool) X(vkResetCommandPool) X(vkAllocateCommandBuffers) X(vkBeginCommandBuffer) \
    X(vkEndCommandBuffer) X(vkCreateFence) X(vkDestroyFence) X(vkWaitForFences) X(vkResetFences) \
    X(vkCreateSemaphore) X(vkDestroySemaphore) X(vkWaitSemaphores) X(vkQueueSubmit2) \
    X(vkCmdPipelineBarrier2) X(vkCmdBeginRendering) X(vkCmdEndRendering) X(vkCmdBindPipeline) \
    X(vkCmdBindDescriptorSets) X(vkCmdSetViewport) X(vkCmdSetScissor) X(vkCmdDraw) \
    X(vkCmdCopyBufferToImage) X(vkCmdCopyImageToBuffer) X(vkCmdBlitImage) X(vkCreateQueryPool) X(vkDestroyQueryPool) \
    X(vkCmdResetQueryPool) X(vkCmdWriteTimestamp2) X(vkGetQueryPoolResults)
#define REFLEX_FNS(X) X(vkSetLatencySleepModeNV) X(vkLatencySleepNV) X(vkSetLatencyMarkerNV)

#ifdef _WIN32
#define SURFACE_FNS(X) X(vkCreateWin32SurfaceKHR)
#else
#define SURFACE_FNS(X)
#endif

#define DECL(n) static PFN_##n n;
static PFN_vkGetInstanceProcAddr vkGetInstanceProcAddr;
GLOBAL_FNS(DECL) INSTANCE_FNS(DECL) SURFACE_FNS(DECL) DEVICE_FNS(DECL) REFLEX_FNS(DECL)
#undef DECL

namespace {

constexpr int FRAMES = 2;
constexpr VkDeviceSize UBO_SIZE = 1 << 20;
constexpr int MAX_PASSES = 256;

struct Buffer { VkBuffer buf = 0; VkDeviceMemory mem = 0; uint8_t *map = nullptr; VkDeviceSize size = 0, used = 0; };
struct Tex {
    VkImage img = 0; VkDeviceMemory mem = 0; VkImageView view = 0;
    VkFormat fmt = VK_FORMAT_UNDEFINED; int w = 0, h = 0, texel = 0;
    VkImageLayout layout = VK_IMAGE_LAYOUT_UNDEFINED; bool target = false;
};
struct Frame {
    VkCommandPool pool = 0; VkCommandBuffer cmd = 0; VkFence fence = 0; VkSemaphore acquired = 0;
    VkDescriptorPool desc = 0; Buffer ubo; std::vector<Buffer> staging; VkQueryPool query = 0; bool timed = false;
    Buffer small; int small_w = 0, small_h = 0; // a preview on its way to the panel
};

VkInstance g_inst; VkPhysicalDevice g_phys; VkDevice g_dev; VkQueue g_queue; uint32_t g_family;
VkSurfaceKHR g_surface; VkSwapchainKHR g_swap; VkFormat g_swap_fmt = VK_FORMAT_B8G8R8A8_UNORM;
std::vector<Tex> g_swap_tex; std::vector<VkSemaphore> g_done;
VkSampler g_sampler; VkDescriptorSetLayout g_set_layout; VkPipelineLayout g_layout;
VkPhysicalDeviceMemoryProperties g_memory; VkPhysicalDeviceProperties g_props;
Frame g_frames[FRAMES]; uint64_t g_frame_no; uint32_t g_image; bool g_in_frame, g_swap_dirty;
int g_vsync = 1; VkExtent2D g_extent;
// A pipeline, made by a worker thread because drivers can take long over it.
struct Pipe {
    std::vector<uint32_t> code[2];
    int32_t fmt = 0, blend = 0;
    VkPipeline pipe = 0;
    enum { WAITING, WORKING, DONE } state = WAITING;
    std::string error;
};
std::mutex g_pipe_lock; std::condition_variable g_pipe_work, g_pipe_done;
std::deque<std::shared_ptr<Pipe>> g_pipe_queue; std::vector<std::thread> g_pipe_threads; bool g_pipe_stop = false;
std::map<int, Tex> g_tex; std::map<int, std::shared_ptr<Pipe>> g_pipes; int g_next_id = 1;
std::vector<std::pair<uint64_t, Tex>> g_dead_tex; std::vector<std::pair<uint64_t, VkPipeline>> g_dead_pipes;
int g_blank; float g_gpu_ms; std::string g_adapters; bm::Path g_capture; int g_preview[2]; int g_small;
bool g_reflex_ok, g_reflex; uint32_t g_reflex_us; VkSemaphore g_reflex_sem; uint64_t g_reflex_value, g_present_id;

void window_size(int &w, int &h) {
#ifdef _WIN32
    RECT r{};
    GetClientRect(bm::main_window(), &r);
    w = r.right; h = r.bottom;
#else
    bm::window_size(&w, &h);
#endif
}

Frame &cur() { return g_frames[g_frame_no % FRAMES]; }

bool check(VkResult r, const char *what) {
    if (r >= 0) return true;
    bm::fail(std::string("Vulkan ") + what + " failed (" + std::to_string((int)r) + ")");
    return false;
}

int memory_type(uint32_t bits, VkMemoryPropertyFlags want) {
    for (uint32_t i = 0; i < g_memory.memoryTypeCount; i++)
        if ((bits >> i & 1) && (g_memory.memoryTypes[i].propertyFlags & want) == want) return (int)i;
    return -1;
}

bool make_buffer(Buffer &b, VkDeviceSize size, VkBufferUsageFlags usage, bool readback = false) {
    VkBufferCreateInfo ci{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO};
    ci.size = size; ci.usage = usage;
    if (!check(vkCreateBuffer(g_dev, &ci, nullptr, &b.buf), "buffer")) return false;
    VkMemoryRequirements rq;
    vkGetBufferMemoryRequirements(g_dev, b.buf, &rq);
    const auto host = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    int type = readback ? memory_type(rq.memoryTypeBits, host | VK_MEMORY_PROPERTY_HOST_CACHED_BIT) : -1;
    if (type < 0) type = memory_type(rq.memoryTypeBits, host);
    VkMemoryAllocateInfo ai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, nullptr, rq.size, (uint32_t)type};
    if (!check(vkAllocateMemory(g_dev, &ai, nullptr, &b.mem), "buffer memory")) return false;
    vkBindBufferMemory(g_dev, b.buf, b.mem, 0);
    vkMapMemory(g_dev, b.mem, 0, VK_WHOLE_SIZE, 0, (void **)&b.map);
    b.size = size; b.used = 0;
    return true;
}

void drop(Buffer &b) {
    if (b.buf) vkDestroyBuffer(g_dev, b.buf, nullptr);
    if (b.mem) vkFreeMemory(g_dev, b.mem, nullptr);
    b = {};
}
void drop(Tex &t) {
    if (t.view) vkDestroyImageView(g_dev, t.view, nullptr);
    if (t.mem) { vkDestroyImage(g_dev, t.img, nullptr); vkFreeMemory(g_dev, t.mem, nullptr); }
    t = {};
}

VkImageView make_view(VkImage img, VkFormat fmt) {
    VkImageViewCreateInfo ci{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO};
    ci.image = img; ci.viewType = VK_IMAGE_VIEW_TYPE_2D; ci.format = fmt;
    ci.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1};
    VkImageView v = 0;
    check(vkCreateImageView(g_dev, &ci, nullptr, &v), "image view");
    return v;
}

VkFormat to_format(int fmt) {
    switch (fmt) {
        case BM_FMT_RGBA16F: return VK_FORMAT_R16G16B16A16_SFLOAT;
        case BM_FMT_RGBA8: return VK_FORMAT_R8G8B8A8_UNORM;
        case BM_FMT_R32F: return VK_FORMAT_R32_SFLOAT;
        case BM_FMT_BGRA8: return VK_FORMAT_B8G8R8A8_UNORM;
        default: return g_swap_fmt;
    }
}

int make_tex(int w, int h, int fmt, bool target) {
    if (!g_dev || w < 1 || h < 1 || w > 16384 || h > 16384) return bm::fail("bad texture size");
    Tex t;
    t.fmt = to_format(fmt); t.w = w; t.h = h; t.target = target; t.texel = fmt == BM_FMT_RGBA16F ? 8 : 4;
    VkImageCreateInfo ci{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO};
    ci.imageType = VK_IMAGE_TYPE_2D; ci.format = t.fmt; ci.extent = {(uint32_t)w, (uint32_t)h, 1};
    ci.mipLevels = ci.arrayLayers = 1; ci.samples = VK_SAMPLE_COUNT_1_BIT;
    ci.usage = VK_IMAGE_USAGE_SAMPLED_BIT | (target ? VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT : VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT);
    if (!check(vkCreateImage(g_dev, &ci, nullptr, &t.img), "image")) return -1;
    VkMemoryRequirements rq;
    vkGetImageMemoryRequirements(g_dev, t.img, &rq);
    VkMemoryAllocateInfo ai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, nullptr, rq.size,
                            (uint32_t)std::max(0, memory_type(rq.memoryTypeBits, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT))};
    if (!check(vkAllocateMemory(g_dev, &ai, nullptr, &t.mem), "image memory")) {
        vkDestroyImage(g_dev, t.img, nullptr);
        return -1;
    }
    vkBindImageMemory(g_dev, t.img, t.mem, 0);
    t.view = make_view(t.img, t.fmt);
    g_tex[g_next_id] = t;
    return g_next_id++;
}

struct Use { VkPipelineStageFlags2 stage; VkAccessFlags2 access; };
Use use_of(VkImageLayout l) {
    switch (l) {
        case VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL:
            return {VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT,
                    VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT | VK_ACCESS_2_COLOR_ATTACHMENT_READ_BIT};
        case VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL:
            return {VK_PIPELINE_STAGE_2_FRAGMENT_SHADER_BIT, VK_ACCESS_2_SHADER_SAMPLED_READ_BIT};
        case VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL:
            return {VK_PIPELINE_STAGE_2_ALL_TRANSFER_BIT, VK_ACCESS_2_TRANSFER_WRITE_BIT};
        case VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL:
            return {VK_PIPELINE_STAGE_2_ALL_TRANSFER_BIT, VK_ACCESS_2_TRANSFER_READ_BIT};
        default: return {VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT, 0};
    }
}

// Also orders repeated writes to one target, so it runs when the layout is unchanged.
void barrier(Tex &t, VkImageLayout to) {
    if (t.layout == to && to == VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL) return;
    const Use a = use_of(t.layout), b = use_of(to);
    VkImageMemoryBarrier2 mb{VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2};
    mb.srcStageMask = a.stage; mb.srcAccessMask = a.access; mb.dstStageMask = b.stage; mb.dstAccessMask = b.access;
    mb.oldLayout = t.layout; mb.newLayout = to;
    mb.srcQueueFamilyIndex = mb.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
    mb.image = t.img; mb.subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1};
    VkDependencyInfo di{VK_STRUCTURE_TYPE_DEPENDENCY_INFO};
    di.imageMemoryBarrierCount = 1; di.pImageMemoryBarriers = &mb;
    vkCmdPipelineBarrier2(cur().cmd, &di);
    t.layout = to;
}

void clear_new(Tex &t) { // gives a never-written texture defined contents
    if (t.layout != VK_IMAGE_LAYOUT_UNDEFINED) return;
    if (t.target) {
        barrier(t, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL);
        VkRenderingAttachmentInfo at{VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO};
        at.imageView = t.view; at.imageLayout = t.layout;
        at.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR; at.storeOp = VK_ATTACHMENT_STORE_OP_STORE;
        VkRenderingInfo ri{VK_STRUCTURE_TYPE_RENDERING_INFO};
        ri.renderArea.extent = {(uint32_t)t.w, (uint32_t)t.h}; ri.layerCount = 1;
        ri.colorAttachmentCount = 1; ri.pColorAttachments = &at;
        vkCmdBeginRendering(cur().cmd, &ri);
        vkCmdEndRendering(cur().cmd);
    } else {
        std::vector<uint8_t> zero((size_t)t.w * t.h * t.texel);
        for (auto &e : g_tex) if (&e.second == &t) { bm::gpu_upload_rows(e.first, zero.data(), (size_t)t.w * t.texel); break; }
    }
}

void drop_swapchain() {
    for (auto &t : g_swap_tex) drop(t);
    for (auto s : g_done) vkDestroySemaphore(g_dev, s, nullptr);
    g_swap_tex.clear(); g_done.clear();
}

void apply_reflex() {
    if (!g_reflex_ok || !g_swap) return;
    VkLatencySleepModeInfoNV m{VK_STRUCTURE_TYPE_LATENCY_SLEEP_MODE_INFO_NV};
    m.lowLatencyMode = g_reflex; m.minimumIntervalUs = g_reflex ? g_reflex_us : 0;
    vkSetLatencySleepModeNV(g_dev, g_swap, &m);
}

// 1 = ready, 0 = no area to draw to, -1 = failed
#ifndef _WIN32
// Android takes the surface away as another app comes to the front, often before it says so.
// The next frame then makes a new one, so this is no failure.
bool g_surface_lost;
bool gone(VkResult r) {
    if (r != VK_ERROR_SURFACE_LOST_KHR && r != VK_ERROR_NATIVE_WINDOW_IN_USE_KHR) return false;
    return g_surface_lost = true;
}
#else
bool gone(VkResult) { return false; }
#endif

int make_swapchain() {
    vkDeviceWaitIdle(g_dev);
    VkSurfaceCapabilitiesKHR caps;
    const VkResult got = vkGetPhysicalDeviceSurfaceCapabilitiesKHR(g_phys, g_surface, &caps);
    if (gone(got)) return 0;
    if (!check(got, "surface")) return -1;
    g_extent = caps.currentExtent;
    if (g_extent.width == UINT32_MAX) {
        int w = 0, h = 0;
        window_size(w, h);
        g_extent = {(uint32_t)w, (uint32_t)h};
    }
    if (!g_extent.width || !g_extent.height) return 0;
    uint32_t n = 0;
    vkGetPhysicalDeviceSurfacePresentModesKHR(g_phys, g_surface, &n, nullptr);
    std::vector<VkPresentModeKHR> modes(n);
    vkGetPhysicalDeviceSurfacePresentModesKHR(g_phys, g_surface, &n, modes.data());
    auto has = [&](VkPresentModeKHR m) { return std::find(modes.begin(), modes.end(), m) != modes.end(); };
    VkPresentModeKHR mode = VK_PRESENT_MODE_FIFO_KHR;
    if (g_vsync == BM_VSYNC_OFF)
        mode = has(VK_PRESENT_MODE_MAILBOX_KHR) ? VK_PRESENT_MODE_MAILBOX_KHR
             : has(VK_PRESENT_MODE_IMMEDIATE_KHR) ? VK_PRESENT_MODE_IMMEDIATE_KHR : mode;
    VkSwapchainLatencyCreateInfoNV latency{VK_STRUCTURE_TYPE_SWAPCHAIN_LATENCY_CREATE_INFO_NV, nullptr, VK_TRUE};
    VkSwapchainCreateInfoKHR ci{VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR, g_reflex_ok ? &latency : nullptr};
    ci.surface = g_surface;
    ci.minImageCount = std::max(caps.minImageCount, 3u);
    if (caps.maxImageCount) ci.minImageCount = std::min(ci.minImageCount, caps.maxImageCount);
    ci.imageFormat = g_swap_fmt; ci.imageColorSpace = VK_COLOR_SPACE_SRGB_NONLINEAR_KHR;
    ci.imageExtent = g_extent; ci.imageArrayLayers = 1;
    ci.imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT;
    ci.preTransform = caps.currentTransform; ci.compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
#ifdef __ANDROID__
    if (caps.supportedTransforms & VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR) ci.preTransform = VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR; // Android turns the picture itself
    if (!(caps.supportedCompositeAlpha & ci.compositeAlpha)) ci.compositeAlpha = VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR;
#endif
    ci.presentMode = mode; ci.clipped = VK_TRUE; ci.oldSwapchain = g_swap;
    VkSwapchainKHR next = 0;
    const VkResult made = vkCreateSwapchainKHR(g_dev, &ci, nullptr, &next);
    if (gone(made)) return 0;
    if (!check(made, "swapchain")) return -1;
    drop_swapchain();
    if (g_swap) vkDestroySwapchainKHR(g_dev, g_swap, nullptr);
    g_swap = next;
    vkGetSwapchainImagesKHR(g_dev, g_swap, &n, nullptr);
    std::vector<VkImage> imgs(n);
    vkGetSwapchainImagesKHR(g_dev, g_swap, &n, imgs.data());
    for (auto img : imgs) {
        Tex t;
        t.img = img; t.fmt = g_swap_fmt; t.w = (int)g_extent.width; t.h = (int)g_extent.height; t.texel = 4; t.target = true;
        t.view = make_view(img, g_swap_fmt);
        g_swap_tex.push_back(t);
        VkSemaphoreCreateInfo si{VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
        VkSemaphore s; vkCreateSemaphore(g_dev, &si, nullptr, &s);
        g_done.push_back(s);
    }
    g_swap_dirty = false;
    apply_reflex();
    return 1;
}

void marker(VkLatencyMarkerNV m) {
    if (!g_reflex_ok || !g_reflex) return;
    VkSetLatencyMarkerInfoNV i{VK_STRUCTURE_TYPE_SET_LATENCY_MARKER_INFO_NV, nullptr, g_present_id, m};
    vkSetLatencyMarkerNV(g_dev, g_swap, &i);
}

void collect(bool all) {
    for (size_t i = 0; i < g_dead_tex.size();)
        if (all || g_dead_tex[i].first + FRAMES <= g_frame_no) { drop(g_dead_tex[i].second); g_dead_tex[i] = g_dead_tex.back(); g_dead_tex.pop_back(); } else i++;
    for (size_t i = 0; i < g_dead_pipes.size();)
        if (all || g_dead_pipes[i].first + FRAMES <= g_frame_no) { vkDestroyPipeline(g_dev, g_dead_pipes[i].second, nullptr); g_dead_pipes[i] = g_dead_pipes.back(); g_dead_pipes.pop_back(); } else i++;
}

bool pick_device(const std::string &want) {
    uint32_t n = 0;
    vkEnumeratePhysicalDevices(g_inst, &n, nullptr);
    std::vector<VkPhysicalDevice> all(n);
    vkEnumeratePhysicalDevices(g_inst, &n, all.data());
    int best = -1;
    g_adapters.clear();
    for (auto d : all) {
        VkPhysicalDeviceProperties p;
        vkGetPhysicalDeviceProperties(d, &p);
        if (p.apiVersion < VK_API_VERSION_1_3) continue;
        uint32_t qn = 0;
        vkGetPhysicalDeviceQueueFamilyProperties(d, &qn, nullptr);
        std::vector<VkQueueFamilyProperties> qs(qn);
        vkGetPhysicalDeviceQueueFamilyProperties(d, &qn, qs.data());
        int family = -1;
        for (uint32_t i = 0; i < qn && family < 0; i++) {
            VkBool32 ok = 0;
            vkGetPhysicalDeviceSurfaceSupportKHR(d, i, g_surface, &ok);
            if (ok && (qs[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) && qs[i].timestampValidBits) family = (int)i;
        }
        if (family < 0) continue;
        g_adapters += (g_adapters.empty() ? "" : "\n") + std::string(p.deviceName);
        int score = p.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU ? 3
                  : p.deviceType == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU ? 2 : 1;
        if (!want.empty() && std::string(p.deviceName).find(want) != std::string::npos) score += 10;
        if (score > best) { best = score; g_phys = d; g_props = p; g_family = (uint32_t)family; }
    }
    if (best < 0) { bm::fail("No graphics card with Vulkan 1.3 was found. Updating the graphics driver may help."); return false; }
    vkGetPhysicalDeviceMemoryProperties(g_phys, &g_memory);
    return true;
}

bool make_device(bool nvidia) {
    uint32_t n = 0;
    vkEnumerateDeviceExtensionProperties(g_phys, nullptr, &n, nullptr);
    std::vector<VkExtensionProperties> ex(n);
    vkEnumerateDeviceExtensionProperties(g_phys, nullptr, &n, ex.data());
    auto has = [&](const char *name) { for (auto &e : ex) if (!strcmp(e.extensionName, name)) return true; return false; };
    std::vector<const char *> on{VK_KHR_SWAPCHAIN_EXTENSION_NAME};
    if (has("VK_KHR_portability_subset")) on.push_back("VK_KHR_portability_subset"); // Vulkan on top of Metal

    VkPhysicalDevicePresentIdFeaturesKHR pid{VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PRESENT_ID_FEATURES_KHR};
    g_reflex_ok = nvidia && has(VK_NV_LOW_LATENCY_2_EXTENSION_NAME) && has(VK_KHR_PRESENT_ID_EXTENSION_NAME);
    VkPhysicalDeviceVulkan13Features f13{VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, g_reflex_ok ? &pid : nullptr};
    VkPhysicalDeviceVulkan12Features f12{VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, &f13};
    VkPhysicalDeviceFeatures2 have{VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, &f12};
    vkGetPhysicalDeviceFeatures2(g_phys, &have);
    if (!f13.dynamicRendering || !f13.synchronization2 || !f12.timelineSemaphore) {
        bm::fail("The graphics driver lacks required Vulkan 1.3 features");
        return false;
    }
    if (g_reflex_ok && !pid.presentId) { g_reflex_ok = false; f13.pNext = nullptr; }
    if (g_reflex_ok) { on.push_back(VK_NV_LOW_LATENCY_2_EXTENSION_NAME); on.push_back(VK_KHR_PRESENT_ID_EXTENSION_NAME); }
    // Turn on only what is used.
    void *tail = f13.pNext;
    f13 = {VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, tail};
    f13.dynamicRendering = f13.synchronization2 = VK_TRUE;
    f12 = {VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, &f13};
    f12.timelineSemaphore = VK_TRUE;
    have = {VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, &f12};

    float prio = 1;
    VkDeviceQueueCreateInfo qi{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
    qi.queueFamilyIndex = g_family; qi.queueCount = 1; qi.pQueuePriorities = &prio;
    VkDeviceCreateInfo ci{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, &have};
    ci.queueCreateInfoCount = 1; ci.pQueueCreateInfos = &qi;
    ci.enabledExtensionCount = (uint32_t)on.size(); ci.ppEnabledExtensionNames = on.data();
    if (!check(vkCreateDevice(g_phys, &ci, nullptr, &g_dev), "device")) return false;
#define LOAD(n) if (!(n = (PFN_##n)vkGetDeviceProcAddr(g_dev, #n))) { bm::fail("missing " #n); return false; }
    DEVICE_FNS(LOAD)
    if (g_reflex_ok) { REFLEX_FNS(LOAD) }
#undef LOAD
    vkGetDeviceQueue(g_dev, g_family, 0, &g_queue);
    return true;
}

bool make_shared() {
    VkSamplerCreateInfo si{VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO};
    si.magFilter = si.minFilter = VK_FILTER_LINEAR;
    si.addressModeU = si.addressModeV = si.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
    vkCreateSampler(g_dev, &si, nullptr, &g_sampler);
    VkDescriptorSetLayoutBinding b[2]{};
    b[0] = {0, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, 1, VK_SHADER_STAGE_FRAGMENT_BIT | VK_SHADER_STAGE_VERTEX_BIT, nullptr};
    b[1] = {1, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, BM_MAX_TEXTURES, VK_SHADER_STAGE_FRAGMENT_BIT, nullptr};
    VkDescriptorSetLayoutCreateInfo li{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO};
    li.bindingCount = 2; li.pBindings = b;
    if (!check(vkCreateDescriptorSetLayout(g_dev, &li, nullptr, &g_set_layout), "set layout")) return false;
    VkPipelineLayoutCreateInfo pi{VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};
    pi.setLayoutCount = 1; pi.pSetLayouts = &g_set_layout;
    if (!check(vkCreatePipelineLayout(g_dev, &pi, nullptr, &g_layout), "pipeline layout")) return false;
    for (auto &f : g_frames) {
        VkCommandPoolCreateInfo ci{VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, nullptr, VK_COMMAND_POOL_CREATE_TRANSIENT_BIT, g_family};
        vkCreateCommandPool(g_dev, &ci, nullptr, &f.pool);
        VkCommandBufferAllocateInfo ai{VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, nullptr, f.pool, VK_COMMAND_BUFFER_LEVEL_PRIMARY, 1};
        vkAllocateCommandBuffers(g_dev, &ai, &f.cmd);
        VkFenceCreateInfo fi{VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, nullptr, VK_FENCE_CREATE_SIGNALED_BIT};
        vkCreateFence(g_dev, &fi, nullptr, &f.fence);
        VkSemaphoreCreateInfo s{VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
        vkCreateSemaphore(g_dev, &s, nullptr, &f.acquired);
        VkDescriptorPoolSize ps[2] = {{VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, MAX_PASSES},
                                      {VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, MAX_PASSES * BM_MAX_TEXTURES}};
        VkDescriptorPoolCreateInfo di{VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO};
        di.maxSets = MAX_PASSES; di.poolSizeCount = 2; di.pPoolSizes = ps;
        vkCreateDescriptorPool(g_dev, &di, nullptr, &f.desc);
        if (!make_buffer(f.ubo, UBO_SIZE, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT)) return false;
        VkQueryPoolCreateInfo qi{VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO};
        qi.queryType = VK_QUERY_TYPE_TIMESTAMP; qi.queryCount = 2;
        vkCreateQueryPool(g_dev, &qi, nullptr, &f.query);
    }
    if (g_reflex_ok) {
        VkSemaphoreTypeCreateInfo ti{VK_STRUCTURE_TYPE_SEMAPHORE_TYPE_CREATE_INFO, nullptr, VK_SEMAPHORE_TYPE_TIMELINE, 0};
        VkSemaphoreCreateInfo s{VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO, &ti};
        vkCreateSemaphore(g_dev, &s, nullptr, &g_reflex_sem);
    }
    g_blank = make_tex(1, 1, BM_FMT_RGBA8, false);
    return g_blank > 0;
}

// Runs on a worker, or on the drawing thread when it cannot wait.
void make_pipe(Pipe &p) {
    VkShaderModule mod[2]{};
    VkPipelineShaderStageCreateInfo st[2]{};
    VkResult r = VK_SUCCESS;
    for (int i = 0; i < 2 && r == VK_SUCCESS; i++) {
        VkShaderModuleCreateInfo mi{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, nullptr, 0, p.code[i].size() * 4, p.code[i].data()};
        r = vkCreateShaderModule(g_dev, &mi, nullptr, &mod[i]);
        st[i].sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
        st[i].stage = i ? VK_SHADER_STAGE_FRAGMENT_BIT : VK_SHADER_STAGE_VERTEX_BIT;
        st[i].module = mod[i]; st[i].pName = "main";
    }
    if (r == VK_SUCCESS) {
        const int32_t fmt = p.fmt, blend = p.blend;
        VkPipelineVertexInputStateCreateInfo vi{VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO};
        VkPipelineInputAssemblyStateCreateInfo ia{VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO};
        ia.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
        VkPipelineViewportStateCreateInfo vp{VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO};
        vp.viewportCount = vp.scissorCount = 1;
        VkPipelineRasterizationStateCreateInfo rs{VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO};
        rs.lineWidth = 1;
        VkPipelineMultisampleStateCreateInfo ms{VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO};
        ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;
        VkPipelineColorBlendAttachmentState a{};
        a.colorWriteMask = 15; a.blendEnable = blend != BM_BLEND_NONE;
        a.srcColorBlendFactor = a.srcAlphaBlendFactor = VK_BLEND_FACTOR_ONE;
        a.dstColorBlendFactor = a.dstAlphaBlendFactor = blend == BM_BLEND_ADD ? VK_BLEND_FACTOR_ONE : VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
        VkPipelineColorBlendStateCreateInfo cb{VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO};
        cb.attachmentCount = 1; cb.pAttachments = &a;
        VkDynamicState dyn[] = {VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR};
        VkPipelineDynamicStateCreateInfo ds{VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO};
        ds.dynamicStateCount = 2; ds.pDynamicStates = dyn;
        const VkFormat f = to_format(fmt);
        VkPipelineRenderingCreateInfo ri{VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO};
        ri.colorAttachmentCount = 1; ri.pColorAttachmentFormats = &f;
        VkGraphicsPipelineCreateInfo pi{VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO, &ri};
        pi.stageCount = 2; pi.pStages = st; pi.pVertexInputState = &vi; pi.pInputAssemblyState = &ia;
        pi.pViewportState = &vp; pi.pRasterizationState = &rs; pi.pMultisampleState = &ms;
        pi.pColorBlendState = &cb; pi.pDynamicState = &ds; pi.layout = g_layout;
        r = vkCreateGraphicsPipelines(g_dev, 0, 1, &pi, nullptr, &p.pipe);
    }
    for (auto m : mod) if (m) vkDestroyShaderModule(g_dev, m, nullptr);
    if (r != VK_SUCCESS) { p.pipe = 0; p.error = "The graphics driver refused a shader (" + std::to_string((int)r) + ")"; }
}
void pipe_worker() {
#ifdef _WIN32
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
#endif
    std::unique_lock<std::mutex> l(g_pipe_lock);
    for (;;) {
        g_pipe_work.wait(l, [] { return g_pipe_stop || !g_pipe_queue.empty(); });
        if (g_pipe_stop) return;
        auto p = g_pipe_queue.front();
        g_pipe_queue.pop_front();
        if (p->state != Pipe::WAITING) continue;
        p->state = Pipe::WORKING;
        l.unlock(); make_pipe(*p); l.lock();
        p->state = Pipe::DONE;
        g_pipe_done.notify_all();
    }
}
// The finished pipeline. Makes it here and now if no worker has started on it.
VkPipeline finished(const std::shared_ptr<Pipe> &p) {
    std::unique_lock<std::mutex> l(g_pipe_lock);
    if (p->state == Pipe::WAITING) {
        p->state = Pipe::WORKING;
        l.unlock(); make_pipe(*p); l.lock();
        p->state = Pipe::DONE;
    }
    g_pipe_done.wait(l, [&] { return p->state == Pipe::DONE; });
    return p->pipe;
}
void stop_pipes() {
    { std::lock_guard<std::mutex> l(g_pipe_lock); g_pipe_stop = true; g_pipe_queue.clear(); }
    g_pipe_work.notify_all();
    for (auto &t : g_pipe_threads) t.join();
    g_pipe_threads.clear(); g_pipe_stop = false;
}
} // namespace

int bm::gpu_upload_rows(int32_t id, const void *src, size_t pitch) {
    auto it = g_tex.find(id);
    if (!g_in_frame || it == g_tex.end() || it->second.target) return bm::fail("upload outside a frame or to a bad texture");
    Tex &t = it->second;
    const size_t row = (size_t)t.w * t.texel;
    const VkDeviceSize need = row * t.h;
    Buffer *b = nullptr;
    for (auto &s : cur().staging) if (s.size - s.used >= need) { b = &s; break; }
    if (!b) {
        Buffer nb;
        if (!make_buffer(nb, std::max<VkDeviceSize>(need, 4 << 20), VK_BUFFER_USAGE_TRANSFER_SRC_BIT)) return -1;
        cur().staging.push_back(nb);
        b = &cur().staging.back();
    }
    for (int y = 0; y < t.h; y++) memcpy(b->map + b->used + row * y, (const uint8_t *)src + pitch * y, row);
    t.layout = VK_IMAGE_LAYOUT_UNDEFINED == t.layout ? t.layout : VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
    barrier(t, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
    VkBufferImageCopy c{};
    c.bufferOffset = b->used; c.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
    c.imageExtent = {(uint32_t)t.w, (uint32_t)t.h, 1};
    vkCmdCopyBufferToImage(cur().cmd, b->buf, t.img, t.layout, 1, &c);
    b->used = (b->used + need + 15) & ~(VkDeviceSize)15;
    barrier(t, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    return 0;
}

extern "C" {

int32_t bm_gpu_init(const uint8_t *adapter, size_t adapter_len, int32_t vsync, int32_t nvidia) {
#ifdef _WIN32
    HMODULE lib = LoadLibraryW(L"vulkan-1.dll");
    if (lib) vkGetInstanceProcAddr = (PFN_vkGetInstanceProcAddr)(void *)GetProcAddress(lib, "vkGetInstanceProcAddr");
    const char *ext[] = {VK_KHR_SURFACE_EXTENSION_NAME, VK_KHR_WIN32_SURFACE_EXTENSION_NAME};
    uint32_t ext_count = 2;
#else
    vkGetInstanceProcAddr = (PFN_vkGetInstanceProcAddr)bm::vulkan_loader();
    uint32_t ext_count = 0;
    const char *const *ext = bm::surface_extensions(&ext_count);
#endif
    if (!vkGetInstanceProcAddr) return bm::fail("Vulkan is not installed. Updating the graphics driver should add it.");
#define LOAD(n) if (!(n = (PFN_##n)vkGetInstanceProcAddr(g_inst, #n))) return bm::fail("missing " #n);
    GLOBAL_FNS(LOAD)
    VkApplicationInfo app{VK_STRUCTURE_TYPE_APPLICATION_INFO};
    app.pApplicationName = "Bloodmilk"; app.apiVersion = VK_API_VERSION_1_3;
    VkInstanceCreateInfo ci{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
    ci.pApplicationInfo = &app; ci.enabledExtensionCount = ext_count; ci.ppEnabledExtensionNames = ext;
    if (!check(vkCreateInstance(&ci, nullptr, &g_inst), "instance")) return -1;
    INSTANCE_FNS(LOAD) SURFACE_FNS(LOAD)
#undef LOAD
#ifdef _WIN32
    VkWin32SurfaceCreateInfoKHR si{VK_STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR};
    si.hinstance = GetModuleHandleW(nullptr); si.hwnd = bm::main_window();
    if (!check(vkCreateWin32SurfaceKHR(g_inst, &si, nullptr, &g_surface), "window surface")) return -1;
#else
    if (!bm::make_surface(g_inst, &g_surface)) return -1;
#endif
    if (!pick_device(bm::str(adapter, adapter_len)) || !make_device(nvidia != 0)) return -1;
    uint32_t n = 0;
    vkGetPhysicalDeviceSurfaceFormatsKHR(g_phys, g_surface, &n, nullptr);
    std::vector<VkSurfaceFormatKHR> fs(n);
    vkGetPhysicalDeviceSurfaceFormatsKHR(g_phys, g_surface, &n, fs.data());
    g_swap_fmt = VK_FORMAT_UNDEFINED;
    for (auto &f : fs)
        if (f.format == VK_FORMAT_B8G8R8A8_UNORM || (f.format == VK_FORMAT_R8G8B8A8_UNORM && !g_swap_fmt)) g_swap_fmt = f.format;
    if (!g_swap_fmt) return bm::fail("The display offers no 8-bit colour format");
    g_vsync = vsync; g_reflex = g_reflex_ok;
    if (!make_shared()) return -1;
    g_swap_dirty = true;
    return 0;
}

void bm_gpu_shutdown(void) {
    if (!g_dev) return;
    stop_pipes(); bm::stop_preview();
    vkDeviceWaitIdle(g_dev);
    collect(true);
    for (auto &t : g_tex) drop(t.second);
    for (auto &p : g_pipes) vkDestroyPipeline(g_dev, p.second->pipe, nullptr);
    g_tex.clear(); g_pipes.clear();
    drop_swapchain();
    if (g_swap) vkDestroySwapchainKHR(g_dev, g_swap, nullptr);
    for (auto &f : g_frames) {
        vkDestroyCommandPool(g_dev, f.pool, nullptr); vkDestroyFence(g_dev, f.fence, nullptr);
        vkDestroySemaphore(g_dev, f.acquired, nullptr); vkDestroyDescriptorPool(g_dev, f.desc, nullptr);
        vkDestroyQueryPool(g_dev, f.query, nullptr); drop(f.ubo); drop(f.small);
        for (auto &b : f.staging) drop(b);
        f = {};
    }
    if (g_reflex_sem) vkDestroySemaphore(g_dev, g_reflex_sem, nullptr);
    vkDestroySampler(g_dev, g_sampler, nullptr); vkDestroyPipelineLayout(g_dev, g_layout, nullptr);
    vkDestroyDescriptorSetLayout(g_dev, g_set_layout, nullptr);
    vkDestroyDevice(g_dev, nullptr); vkDestroySurfaceKHR(g_inst, g_surface, nullptr); vkDestroyInstance(g_inst, nullptr);
    g_dev = 0; g_swap = 0; g_inst = 0; g_reflex_sem = 0;
}

int32_t bm_gpu_name(uint8_t *out, size_t cap) { return bm::give(g_props.deviceName, out, cap); }
int32_t bm_gpu_adapters(uint8_t *out, size_t cap) { return bm::give(g_adapters, out, cap); }
int32_t bm_gpu_set_vsync(int32_t v) { if (v != g_vsync) { g_vsync = v; g_swap_dirty = true; } return 0; }
int32_t bm_gpu_set_reflex(int32_t on, uint32_t us) {
    g_reflex = g_reflex_ok && on; g_reflex_us = us;
    apply_reflex();
    return g_reflex ? 1 : 0;
}
float bm_gpu_ms(void) { return g_gpu_ms; }

int32_t bm_tex_target(int32_t w, int32_t h, int32_t fmt) { return make_tex(w, h, fmt, true); }
int32_t bm_tex_data(int32_t w, int32_t h, int32_t fmt) { return make_tex(w, h, fmt, false); }
void bm_tex_free(int32_t id) {
    auto it = g_tex.find(id);
    if (it == g_tex.end() || id == g_blank) return;
    g_dead_tex.push_back({g_frame_no, it->second});
    g_tex.erase(it);
}
int32_t bm_tex_upload(int32_t id, const uint8_t *data, size_t len) {
    auto it = g_tex.find(id);
    if (it == g_tex.end()) return bm::fail("no such texture");
    const size_t row = (size_t)it->second.w * it->second.texel;
    if (len < row * it->second.h) return bm::fail("texture data is too short");
    return bm::gpu_upload_rows(id, data, row);
}
int32_t bm_tex_upload_f32(int32_t id, const float *data, size_t count) { return bm_tex_upload(id, (const uint8_t *)data, count * 4); }

int32_t bm_pipe_create(const uint8_t *vert, size_t vn, const uint8_t *frag, size_t fn, int32_t fmt, int32_t blend) {
    if (!g_dev || vn < 20 || fn < 20 || vn % 4 || fn % 4) return bm::fail("bad shader data");
    auto p = std::make_shared<Pipe>();
    const uint8_t *src[2] = {vert, frag}; const size_t len[2] = {vn, fn};
    for (int i = 0; i < 2; i++) {
        p->code[i].resize(len[i] / 4);
        memcpy(p->code[i].data(), src[i], len[i]);
        if (p->code[i][0] != 0x07230203) return bm::fail("not a SPIR-V shader");
#ifdef __APPLE__
        // Metal reads shaders as C++, where a GLSL name such as "friend" can be a keyword. Without names it makes up its own.
        std::vector<uint32_t> &c = p->code[i];
        size_t to = 5;
        for (size_t at = 5, n; at < c.size() && (n = c[at] >> 16) && at + n <= c.size(); at += n)
            if (const uint32_t op = c[at] & 0xffff; op != 5 && op != 6) { std::copy_n(c.begin() + (long)at, n, c.begin() + (long)to); to += n; } // OpName, OpMemberName
        c.resize(to);
#endif
    }
    p->fmt = fmt; p->blend = blend;
    if (g_pipe_threads.empty())
        for (unsigned i = 0, n = std::clamp(std::thread::hardware_concurrency() / 2, 1u, 6u); i < n; i++) g_pipe_threads.emplace_back(pipe_worker);
    { std::lock_guard<std::mutex> l(g_pipe_lock); g_pipe_queue.push_back(p); }
    g_pipe_work.notify_one();
    g_pipes[g_next_id] = p;
    return g_next_id++;
}
int32_t bm_pipe_wait(int32_t id) {
    auto it = g_pipes.find(id);
    if (it == g_pipes.end()) return bm::fail("no such pipeline");
    return finished(it->second) ? 0 : bm::fail(it->second->error);
}
void bm_pipe_free(int32_t id) {
    auto it = g_pipes.find(id);
    if (it == g_pipes.end()) return;
    if (VkPipeline p = finished(it->second)) g_dead_pipes.push_back({g_frame_no, p});
    g_pipes.erase(it);
}

int32_t bm_frame_begin(int32_t *w, int32_t *h) {
    if (!g_dev || g_in_frame) return bm::fail("frame already open");
    if (g_reflex_ok && g_reflex && g_swap) {
        g_present_id++;
        VkLatencySleepInfoNV si{VK_STRUCTURE_TYPE_LATENCY_SLEEP_INFO_NV, nullptr, g_reflex_sem, ++g_reflex_value};
        if (vkLatencySleepNV(g_dev, g_swap, &si) == VK_SUCCESS) {
            VkSemaphoreWaitInfo wi{VK_STRUCTURE_TYPE_SEMAPHORE_WAIT_INFO, nullptr, 0, 1, &g_reflex_sem, &g_reflex_value};
            vkWaitSemaphores(g_dev, &wi, 100000000);
        }
        marker(VK_LATENCY_MARKER_SIMULATION_START_NV);
    }
    Frame &f = cur();
    if (vkWaitForFences(g_dev, 1, &f.fence, VK_TRUE, 2000000000) != VK_SUCCESS) return bm::fail("The graphics card stopped responding");
    int ww = 0, wh = 0;
    window_size(ww, wh);
    if (ww < 1 || wh < 1) return 0;
#ifndef _WIN32
    if (bm::surface_lost() || g_surface_lost) {
        g_surface_lost = true;
        vkDeviceWaitIdle(g_dev);
        drop_swapchain();
        if (g_swap) vkDestroySwapchainKHR(g_dev, g_swap, nullptr);
        if (g_surface) vkDestroySurfaceKHR(g_inst, g_surface, nullptr);
        g_swap = 0; g_surface = 0;
        if (!bm::make_surface(g_inst, &g_surface)) return 0; // not there yet, so try again next frame
        g_surface_lost = false; g_swap_dirty = true;
    }
#endif
    if (!g_swap || (uint32_t)ww != g_extent.width || (uint32_t)wh != g_extent.height) g_swap_dirty = true;
    for (int tries = 0;; tries++) {
        if (g_swap_dirty) { int s = make_swapchain(); if (s <= 0) return s; }
        VkResult a = vkAcquireNextImageKHR(g_dev, g_swap, 1000000000, f.acquired, 0, &g_image);
        if (a == VK_SUCCESS || a == VK_SUBOPTIMAL_KHR) break;
        if (a == VK_TIMEOUT || a == VK_NOT_READY) return 0;
        if (gone(a)) return 0;
        if (a != VK_ERROR_OUT_OF_DATE_KHR || tries > 2) { check(a, "acquire"); return -1; }
        g_swap_dirty = true;
    }
    if (f.timed) {
        uint64_t t[2];
        if (vkGetQueryPoolResults(g_dev, f.query, 0, 2, sizeof t, t, 8, VK_QUERY_RESULT_64_BIT) == VK_SUCCESS)
            g_gpu_ms = (float)((double)(t[1] - t[0]) * g_props.limits.timestampPeriod * 1e-6);
    }
    if (f.small_w) { // the fence says the copy is done
        if (g_swap_fmt == VK_FORMAT_R8G8B8A8_UNORM)
            for (size_t i = 0; i < (size_t)f.small_w * f.small_h; i++) std::swap(f.small.map[i * 4], f.small.map[i * 4 + 2]);
        bm::send_preview(f.small_w, f.small_h, f.small.map);
        f.small_w = 0;
    }
    collect(false);
    vkResetFences(g_dev, 1, &f.fence);
    vkResetCommandPool(g_dev, f.pool, 0);
    vkResetDescriptorPool(g_dev, f.desc, 0);
    f.ubo.used = 0;
    for (auto &b : f.staging) b.used = 0;
    VkCommandBufferBeginInfo bi{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, nullptr, VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT};
    vkBeginCommandBuffer(f.cmd, &bi);
    vkCmdResetQueryPool(f.cmd, f.query, 0, 2);
    vkCmdWriteTimestamp2(f.cmd, VK_PIPELINE_STAGE_2_TOP_OF_PIPE_BIT, f.query, 0);
    f.timed = true;
    g_swap_tex[g_image].layout = VK_IMAGE_LAYOUT_UNDEFINED;
    g_in_frame = true;
    clear_new(g_tex[g_blank]);
    *w = (int32_t)g_extent.width; *h = (int32_t)g_extent.height;
    return 1;
}

int32_t bm_pass(int32_t target, int32_t pipe, const int32_t *tex, size_t tn, const float *u, size_t un,
                float x, float y, float w, float h, int32_t clear) {
    if (!g_in_frame) return bm::fail("pass outside a frame");
    auto p = g_pipes.find(pipe);
    auto ti = g_tex.find(target);
    if (p == g_pipes.end() || (target && (ti == g_tex.end() || !ti->second.target)) || tn > BM_MAX_TEXTURES)
        return bm::fail("bad pass arguments");
    const VkPipeline pipeline = finished(p->second);
    if (!pipeline) return bm::fail(p->second->error);
    Tex &dst = target ? ti->second : g_swap_tex[g_image];
    Frame &f = cur();
    const VkDeviceSize bytes = std::max<size_t>(un * 4, 16), align = std::max<VkDeviceSize>(g_props.limits.minUniformBufferOffsetAlignment, 16);
    if (f.ubo.used + bytes > UBO_SIZE) return bm::fail("too many passes in one frame");
    const uint32_t offset = (uint32_t)f.ubo.used;
    if (un) memcpy(f.ubo.map + offset, u, un * 4);
    f.ubo.used = (f.ubo.used + bytes + align - 1) / align * align;

    VkDescriptorSet set;
    VkDescriptorSetAllocateInfo ai{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, nullptr, f.desc, 1, &g_set_layout};
    if (vkAllocateDescriptorSets(g_dev, &ai, &set) != VK_SUCCESS) return bm::fail("too many passes in one frame");
    VkDescriptorImageInfo ii[BM_MAX_TEXTURES];
    for (int i = 0; i < BM_MAX_TEXTURES; i++) {
        auto t = (size_t)i < tn ? g_tex.find(tex[i]) : g_tex.end();
        if (t == g_tex.end() || t->first == target) t = g_tex.find(g_blank);
        clear_new(t->second);
        barrier(t->second, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        ii[i] = {g_sampler, t->second.view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL};
    }
    VkDescriptorBufferInfo bi{f.ubo.buf, 0, bytes};
    VkWriteDescriptorSet ws[2]{};
    ws[0].sType = ws[1].sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET;
    ws[0].dstSet = ws[1].dstSet = set;
    ws[0].descriptorCount = 1; ws[0].descriptorType = VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC; ws[0].pBufferInfo = &bi;
    ws[1].dstBinding = 1; ws[1].descriptorCount = BM_MAX_TEXTURES;
    ws[1].descriptorType = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER; ws[1].pImageInfo = ii;
    vkUpdateDescriptorSets(g_dev, 2, ws, 0, nullptr);

    const bool fresh = dst.layout == VK_IMAGE_LAYOUT_UNDEFINED;
    barrier(dst, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL);
    VkRenderingAttachmentInfo at{VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO};
    at.imageView = dst.view; at.imageLayout = dst.layout;
#ifdef _WIN32
    const bool all = false;
#else
    // Phones and Macs draw in small tiles. Fetching a picture that is about to be covered is their dearest step.
    const bool all = p->second->blend == BM_BLEND_NONE && x <= 0 && y <= 0 && x + w >= (float)dst.w && y + h >= (float)dst.h;
#endif
    at.loadOp = clear || fresh || all ? VK_ATTACHMENT_LOAD_OP_CLEAR : VK_ATTACHMENT_LOAD_OP_LOAD;
    at.storeOp = VK_ATTACHMENT_STORE_OP_STORE;
    VkRenderingInfo ri{VK_STRUCTURE_TYPE_RENDERING_INFO};
    ri.renderArea.extent = {(uint32_t)dst.w, (uint32_t)dst.h}; ri.layerCount = 1;
    ri.colorAttachmentCount = 1; ri.pColorAttachments = &at;
    vkCmdBeginRendering(f.cmd, &ri);
    const float lim = 16000.f;
    const float x0 = std::clamp(x, 0.f, (float)dst.w), y0 = std::clamp(y, 0.f, (float)dst.h);
    const float x1 = std::clamp(x + w, 0.f, (float)dst.w), y1 = std::clamp(y + h, 0.f, (float)dst.h);
    if (x1 > x0 && y1 > y0 && w <= lim && h <= lim && x > -lim && y > -lim) {
        VkViewport vp{x, y, w, h, 0, 1};
        VkRect2D sc{{(int32_t)x0, (int32_t)y0}, {(uint32_t)(x1 + .999f) - (uint32_t)x0, (uint32_t)(y1 + .999f) - (uint32_t)y0}};
        vkCmdBindPipeline(f.cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
        vkCmdBindDescriptorSets(f.cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, g_layout, 0, 1, &set, 1, &offset);
        vkCmdSetViewport(f.cmd, 0, 1, &vp);
        vkCmdSetScissor(f.cmd, 0, 1, &sc);
        vkCmdDraw(f.cmd, 3, 1, 0, 0);
    }
    vkCmdEndRendering(f.cmd);
    return 0;
}

int32_t bm_gpu_capture(const uint8_t *path, size_t len) { g_capture = bm::to_path(bm::str(path, len)); return 0; }

int32_t bm_gpu_preview(int32_t w, int32_t h) {
    if (w < 16 || h < 16 || w > 1920 || h > 1920) return bm::fail("bad preview size");
    g_preview[0] = w; g_preview[1] = h;
    return 0;
}

// Shrinks the finished picture and copies it to memory. Read when this frame's turn comes again.
static void small_copy(Frame &f, Tex &img) {
    const int w = g_preview[0], h = g_preview[1];
    g_preview[0] = 0;
    auto it = g_tex.find(g_small);
    if (it == g_tex.end() || it->second.w != w || it->second.h != h || it->second.fmt != g_swap_fmt) {
        bm_tex_free(g_small);
        g_small = make_tex(w, h, BM_FMT_SWAPCHAIN, false);
        if (g_small <= 0) return;
        it = g_tex.find(g_small);
    }
    const VkDeviceSize size = (VkDeviceSize)w * h * 4;
    if (f.small.size != size) { drop(f.small); if (!make_buffer(f.small, size, VK_BUFFER_USAGE_TRANSFER_DST_BIT, true)) return; }
    Tex &to = it->second;
    barrier(img, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
    barrier(to, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
    VkImageBlit b{};
    b.srcSubresource = b.dstSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
    b.srcOffsets[1] = {img.w, img.h, 1}; b.dstOffsets[1] = {w, h, 1};
    vkCmdBlitImage(f.cmd, img.img, img.layout, to.img, to.layout, 1, &b, VK_FILTER_LINEAR);
    barrier(to, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
    VkBufferImageCopy c{};
    c.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1}; c.imageExtent = {(uint32_t)w, (uint32_t)h, 1};
    vkCmdCopyImageToBuffer(f.cmd, to.img, to.layout, f.small.buf, 1, &c);
    f.small_w = w; f.small_h = h;
}

int32_t bm_frame_end(void) {
    if (!g_in_frame) return bm::fail("no frame is open");
    g_in_frame = false;
    Frame &f = cur();
    Tex &img = g_swap_tex[g_image];
    Buffer shot;
    if (!g_capture.empty() && make_buffer(shot, (VkDeviceSize)img.w * img.h * 4, VK_BUFFER_USAGE_TRANSFER_DST_BIT, true)) {
        barrier(img, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
        VkBufferImageCopy c{};
        c.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1}; c.imageExtent = {(uint32_t)img.w, (uint32_t)img.h, 1};
        vkCmdCopyImageToBuffer(f.cmd, img.img, img.layout, shot.buf, 1, &c);
    }
    if (g_preview[0]) small_copy(f, img);
    barrier(img, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR);
    vkCmdWriteTimestamp2(f.cmd, VK_PIPELINE_STAGE_2_BOTTOM_OF_PIPE_BIT, f.query, 1);
    vkEndCommandBuffer(f.cmd);
    marker(VK_LATENCY_MARKER_SIMULATION_END_NV);
    marker(VK_LATENCY_MARKER_RENDERSUBMIT_START_NV);
    const bool rx = g_reflex_ok && g_reflex && g_present_id;
    VkLatencySubmissionPresentIdNV lp{VK_STRUCTURE_TYPE_LATENCY_SUBMISSION_PRESENT_ID_NV, nullptr, g_present_id};
    VkSemaphoreSubmitInfo wait{VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO}, sig = wait;
    wait.semaphore = f.acquired; wait.stageMask = VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT;
    sig.semaphore = g_done[g_image]; sig.stageMask = VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT;
    VkCommandBufferSubmitInfo cs{VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO, nullptr, f.cmd};
    VkSubmitInfo2 si{VK_STRUCTURE_TYPE_SUBMIT_INFO_2, rx ? &lp : nullptr};
    si.waitSemaphoreInfoCount = si.signalSemaphoreInfoCount = si.commandBufferInfoCount = 1;
    si.pWaitSemaphoreInfos = &wait; si.pSignalSemaphoreInfos = &sig; si.pCommandBufferInfos = &cs;
    if (!check(vkQueueSubmit2(g_queue, 1, &si, f.fence), "submit")) return -1;
    marker(VK_LATENCY_MARKER_RENDERSUBMIT_END_NV);
    marker(VK_LATENCY_MARKER_PRESENT_START_NV);
    VkPresentIdKHR id{VK_STRUCTURE_TYPE_PRESENT_ID_KHR, nullptr, 1, &g_present_id};
    VkPresentInfoKHR pi{VK_STRUCTURE_TYPE_PRESENT_INFO_KHR, rx ? &id : nullptr};
    pi.waitSemaphoreCount = 1; pi.pWaitSemaphores = &g_done[g_image];
    pi.swapchainCount = 1; pi.pSwapchains = &g_swap; pi.pImageIndices = &g_image;
    VkResult r = vkQueuePresentKHR(g_queue, &pi);
    bm::picture_started();
    marker(VK_LATENCY_MARKER_PRESENT_END_NV);
    if (r == VK_ERROR_OUT_OF_DATE_KHR || r == VK_SUBOPTIMAL_KHR) g_swap_dirty = true;
    else if (!gone(r) && !check(r, "present")) return -1;
    if (shot.buf) {
        vkWaitForFences(g_dev, 1, &f.fence, VK_TRUE, UINT64_MAX);
        if (g_swap_fmt == VK_FORMAT_R8G8B8A8_UNORM)
            for (size_t i = 0; i < (size_t)img.w * img.h; i++) std::swap(shot.map[i * 4], shot.map[i * 4 + 2]);
        bm::save_png(g_capture, img.w, img.h, shot.map);
        drop(shot);
    }
    g_capture.clear();
    g_frame_no++;
    return 0;
}

} // extern "C"
