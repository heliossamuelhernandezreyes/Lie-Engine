// Offscreen Vulkan diagnostic for the traversal functions extracted by check.py.
// This is a compute-kernel control experiment, not a complete game renderer.
#include <algorithm>
#include <array>
#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <memory>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>
#include <vulkan/vulkan.h>
namespace fs = std::filesystem;
using Clock = std::chrono::steady_clock;
static int phase_stage(int stage) {
  return stage >= 13 && stage <= 16 ? std::array<int,4>{2,9,12,11}[stage-13] : stage;
}
static void ok(VkResult r, const char *op) {
  if (r != VK_SUCCESS)
    throw std::runtime_error(std::string(op) + ": " + std::to_string(r));
}
static std::vector<uint8_t> read(const fs::path &p) {
  std::ifstream f(p, std::ios::binary | std::ios::ate);
  if (!f)
    throw std::runtime_error("open " + p.string());
  auto n = f.tellg();
  if (n < 0)
    throw std::runtime_error("size");
  std::vector<uint8_t> b(static_cast<size_t>(n));
  f.seekg(0);
  if (!b.empty() && !f.read(reinterpret_cast<char *>(b.data()), n))
    throw std::runtime_error("read");
  return b;
}
static std::string quoted(const std::string &s) {
  std::ostringstream o;
  o << '"';
  for (unsigned char c : s) {
    if (c == '"' || c == '\\')
      o << '\\';
    if (c >= 32)
      o << c;
  }
  return o.str() + '"';
}
struct Buffer {
  VkBuffer handle = VK_NULL_HANDLE;
  VkDeviceMemory memory = VK_NULL_HANDLE;
  void *map = nullptr;
  VkDeviceSize size = 0;
};
struct Context {
  VkInstance instance = VK_NULL_HANDLE;
  VkPhysicalDevice physical = VK_NULL_HANDLE;
  VkDevice device = VK_NULL_HANDLE;
  VkQueue queue = VK_NULL_HANDLE;
  VkPhysicalDeviceProperties props{};
  VkPhysicalDeviceMemoryProperties memory{};
  uint32_t family = 0, valid_bits = 0;
  VkDescriptorSetLayout set_layout = VK_NULL_HANDLE;
  VkPipelineLayout pipeline_layout = VK_NULL_HANDLE;
  VkDescriptorPool descriptor_pool = VK_NULL_HANDLE;
  VkCommandPool command_pool = VK_NULL_HANDLE;
  VkCommandBuffer command = VK_NULL_HANDLE;
  VkFence fence = VK_NULL_HANDLE;
  VkQueryPool queries = VK_NULL_HANDLE;
  std::vector<Buffer> buffers;
  std::map<int, VkPipeline> pipelines;
  ~Context() {
    if (device) {
      vkDeviceWaitIdle(device);
      for (auto &p : pipelines)
        vkDestroyPipeline(device, p.second, nullptr);
      if (queries)
        vkDestroyQueryPool(device, queries, nullptr);
      if (fence)
        vkDestroyFence(device, fence, nullptr);
      if (command_pool)
        vkDestroyCommandPool(device, command_pool, nullptr);
      if (descriptor_pool)
        vkDestroyDescriptorPool(device, descriptor_pool, nullptr);
      if (pipeline_layout)
        vkDestroyPipelineLayout(device, pipeline_layout, nullptr);
      if (set_layout)
        vkDestroyDescriptorSetLayout(device, set_layout, nullptr);
      for (auto &b : buffers) {
        if (b.map)
          vkUnmapMemory(device, b.memory);
        if (b.handle)
          vkDestroyBuffer(device, b.handle, nullptr);
        if (b.memory)
          vkFreeMemory(device, b.memory, nullptr);
      }
      vkDestroyDevice(device, nullptr);
    }
    if (instance)
      vkDestroyInstance(instance, nullptr);
  }
  void init() {
    VkApplicationInfo app{VK_STRUCTURE_TYPE_APPLICATION_INFO};
    app.pApplicationName = "LIE exact compute replay";
    app.apiVersion = VK_API_VERSION_1_2;
    VkInstanceCreateInfo ci{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
    ci.pApplicationInfo = &app;
    ok(vkCreateInstance(&ci, nullptr, &instance), "instance");
    uint32_t count = 0;
    ok(vkEnumeratePhysicalDevices(instance, &count, nullptr), "devices");
    if (!count)
      throw std::runtime_error("no Vulkan device");
    std::vector<VkPhysicalDevice> all(count);
    ok(vkEnumeratePhysicalDevices(instance, &count, all.data()), "devices");
    bool found = false;
    for (auto p : all) {
      uint32_t n = 0;
      vkGetPhysicalDeviceQueueFamilyProperties(p, &n, nullptr);
      std::vector<VkQueueFamilyProperties> q(n);
      vkGetPhysicalDeviceQueueFamilyProperties(p, &n, q.data());
      for (uint32_t i = 0; i < n; i++)
        if ((q[i].queueFlags & VK_QUEUE_COMPUTE_BIT) &&
            q[i].timestampValidBits) {
          physical = p;
          family = i;
          valid_bits = q[i].timestampValidBits;
          found = true;
          break;
        }
      if (found)
        break;
    }
    if (!found)
      throw std::runtime_error("compute timestamps unavailable");
    vkGetPhysicalDeviceProperties(physical, &props);
    vkGetPhysicalDeviceMemoryProperties(physical, &memory);
    if (props.limits.maxPerStageDescriptorStorageBuffers < 12 ||
        props.limits.maxDescriptorSetStorageBuffers < 12)
      throw std::runtime_error("twelve storage bindings unavailable");
    float priority = 1;
    VkDeviceQueueCreateInfo qc{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
    qc.queueFamilyIndex = family;
    qc.queueCount = 1;
    qc.pQueuePriorities = &priority;
    VkDeviceCreateInfo dc{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO};
    dc.queueCreateInfoCount = 1;
    dc.pQueueCreateInfos = &qc;
    ok(vkCreateDevice(physical, &dc, nullptr, &device), "device");
    vkGetDeviceQueue(device, family, 0, &queue);
    const std::array<uint32_t, 12> bindings = {0, 1, 2,  3,  4,  5,
                                               6, 7, 13, 14, 15, 20};
    std::array<VkDescriptorSetLayoutBinding, 12> layout{};
    for (size_t i = 0; i < bindings.size(); i++)
      layout[i] = {bindings[i], i>=8 ? VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER : VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1,
                   VK_SHADER_STAGE_COMPUTE_BIT, nullptr};
    VkDescriptorSetLayoutCreateInfo lc{
        VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO};
    lc.bindingCount = layout.size();
    lc.pBindings = layout.data();
    ok(vkCreateDescriptorSetLayout(device, &lc, nullptr, &set_layout),
       "descriptor layout");
    VkPushConstantRange range{VK_SHADER_STAGE_COMPUTE_BIT, 0, 16};
    VkPipelineLayoutCreateInfo pc{
        VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};
    pc.setLayoutCount = 1;
    pc.pSetLayouts = &set_layout;
    pc.pushConstantRangeCount = 1;
    pc.pPushConstantRanges = &range;
    ok(vkCreatePipelineLayout(device, &pc, nullptr, &pipeline_layout),
       "pipeline layout");
    VkDescriptorPoolSize ps[2] = {{VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1024}, {VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 128}};
    VkDescriptorPoolCreateInfo pool{
        VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO};
    pool.maxSets = 64;
    pool.poolSizeCount = 2;
    pool.pPoolSizes = ps;
    ok(vkCreateDescriptorPool(device, &pool, nullptr, &descriptor_pool),
       "descriptor pool");
    VkCommandPoolCreateInfo cc{VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO};
    cc.queueFamilyIndex = family;
    cc.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT;
    ok(vkCreateCommandPool(device, &cc, nullptr, &command_pool),
       "command pool");
    VkCommandBufferAllocateInfo ca{
        VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO};
    ca.commandPool = command_pool;
    ca.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
    ca.commandBufferCount = 1;
    ok(vkAllocateCommandBuffers(device, &ca, &command), "command");
    VkFenceCreateInfo fc{VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
    ok(vkCreateFence(device, &fc, nullptr, &fence), "fence");
    VkQueryPoolCreateInfo query{VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO};
    query.queryType = VK_QUERY_TYPE_TIMESTAMP;
    query.queryCount = 6;
    ok(vkCreateQueryPool(device, &query, nullptr, &queries), "timestamps");
  }
  size_t buffer(VkDeviceSize size, const std::vector<uint8_t> &initial = {}) {
    if (!size || size > props.limits.maxStorageBufferRange ||
        initial.size() > size)
      throw std::runtime_error("storage buffer range");
    Buffer b;
    b.size = size;
    VkBufferCreateInfo ci{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO};
    ci.size = size;
    ci.usage = VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_INDIRECT_BUFFER_BIT;
    ci.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
    ok(vkCreateBuffer(device, &ci, nullptr, &b.handle), "buffer");
    VkMemoryRequirements req{};
    vkGetBufferMemoryRequirements(device, b.handle, &req);
    uint32_t type = UINT32_MAX;
    for (uint32_t i = 0; i < memory.memoryTypeCount; i++)
      if ((req.memoryTypeBits & (1u << i)) &&
          ((memory.memoryTypes[i].propertyFlags &
            (VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT |
             VK_MEMORY_PROPERTY_HOST_COHERENT_BIT)) ==
           (VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT |
            VK_MEMORY_PROPERTY_HOST_COHERENT_BIT))) {
        type = i;
        break;
      }
    if (type == UINT32_MAX)
      throw std::runtime_error("host coherent memory unavailable");
    VkMemoryAllocateInfo ai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
    ai.allocationSize = req.size;
    ai.memoryTypeIndex = type;
    ok(vkAllocateMemory(device, &ai, nullptr, &b.memory), "memory");
    ok(vkBindBufferMemory(device, b.handle, b.memory, 0), "bind buffer");
    ok(vkMapMemory(device, b.memory, 0, size, 0, &b.map), "map");
    std::memset(b.map, 0, size);
    if (!initial.empty())
      std::memcpy(b.map, initial.data(), initial.size());
    buffers.push_back(b);
    return buffers.size() - 1;
  }
  size_t input(const fs::path &file) {
    auto b = read(file);
    return buffer(b.size(), b);
  }
  VkDescriptorSet descriptors(const std::map<int, size_t> &map) {
    VkDescriptorSet set;
    VkDescriptorSetAllocateInfo ai{
        VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO};
    ai.descriptorPool = descriptor_pool;
    ai.descriptorSetCount = 1;
    ai.pSetLayouts = &set_layout;
    ok(vkAllocateDescriptorSets(device, &ai, &set), "descriptor set");
    std::vector<VkDescriptorBufferInfo> infos;
    std::vector<VkWriteDescriptorSet> writes;
    infos.reserve(map.size());
    writes.reserve(map.size());
    for (auto [binding, index] : map) {
      const auto &b = buffers.at(index);
      infos.push_back({b.handle, 0, b.size});
      VkWriteDescriptorSet w{VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET};
      w.dstSet = set;
      w.dstBinding = binding;
      w.descriptorCount = 1;
      w.descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
      w.pBufferInfo = &infos.back();
      writes.push_back(w);
    }
    vkUpdateDescriptorSets(device, writes.size(), writes.data(), 0, nullptr);
    return set;
  }
  void shader(int stage, const fs::path &path) {
    auto bytes = read(path);
    if (bytes.empty() || bytes.size() % 4)
      throw std::runtime_error("SPIR-V size");
    std::vector<uint32_t> code(bytes.size() / 4);
    std::memcpy(code.data(), bytes.data(), bytes.size());
    VkShaderModuleCreateInfo sc{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO};
    sc.codeSize = bytes.size();
    sc.pCode = code.data();
    VkShaderModule module;
    ok(vkCreateShaderModule(device, &sc, nullptr, &module), "SPIR-V");
    VkComputePipelineCreateInfo pc{
        VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO};
    pc.stage.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
    pc.stage.stage = VK_SHADER_STAGE_COMPUTE_BIT;
    pc.stage.module = module;
    pc.stage.pName = "main";
    pc.layout = pipeline_layout;
    auto result = vkCreateComputePipelines(device, VK_NULL_HANDLE, 1, &pc,
                                           nullptr, &pipelines[stage]);
    vkDestroyShaderModule(device, module, nullptr);
    ok(result, "pipeline");
  }
  void barrier() {
    VkMemoryBarrier b{VK_STRUCTURE_TYPE_MEMORY_BARRIER};
    b.srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT;
    b.dstAccessMask = VK_ACCESS_SHADER_READ_BIT | VK_ACCESS_SHADER_WRITE_BIT |
                      VK_ACCESS_INDIRECT_COMMAND_READ_BIT;
    vkCmdPipelineBarrier(command, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,
                         VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT |
                             VK_PIPELINE_STAGE_DRAW_INDIRECT_BIT, 0, 1, &b, 0,
                         nullptr, 0, nullptr);
  }
  void dispatch(int stage, VkDescriptorSet set, uint32_t count) {
    if (!count)
      return;
    const int32_t phase[4] = {phase_stage(stage), 2, 1, 0};
    vkCmdBindPipeline(command, VK_PIPELINE_BIND_POINT_COMPUTE,
                      pipelines.at(stage));
    vkCmdBindDescriptorSets(command, VK_PIPELINE_BIND_POINT_COMPUTE,
                            pipeline_layout, 0, 1, &set, 0, nullptr);
    vkCmdPushConstants(command, pipeline_layout, VK_SHADER_STAGE_COMPUTE_BIT, 0,
                       16, phase);
    uint32_t groups = (count + 63) / 64, x = std::min(groups, 32768u),
             y = (groups + x - 1) / x;
    vkCmdDispatch(command, x, y, 1);
    barrier();
  }
  struct Tex { VkImage image{}; VkDeviceMemory mem{}; VkImageView view{}; VkSampler sampler{}; };
  std::vector<Tex> tex;
  void texture(VkDescriptorSet set, uint32_t binding, VkFormat fmt, uint32_t w, uint32_t h, bool cube, bool linear, const std::string &file, int levels=1){
    auto bytes=read(file); auto index=buffer(bytes.size(),bytes);
    auto &t=tex.emplace_back();
    uint32_t n=cube?6:1;
    VkImageCreateInfo img{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO};
    img.flags=cube?VK_IMAGE_CREATE_CUBE_COMPATIBLE_BIT:0; img.imageType=VK_IMAGE_TYPE_2D; img.format=fmt; img.extent={w,h,1}; img.mipLevels=levels; img.arrayLayers=n;
    img.samples=VK_SAMPLE_COUNT_1_BIT; img.tiling=VK_IMAGE_TILING_OPTIMAL; img.usage=VK_IMAGE_USAGE_TRANSFER_DST_BIT|VK_IMAGE_USAGE_SAMPLED_BIT;
    ok(vkCreateImage(device,&img,nullptr,&t.image),"create image");
    VkMemoryRequirements req{};
    vkGetImageMemoryRequirements(device,t.image,&req);
    VkMemoryAllocateInfo meminfo{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO}; meminfo.allocationSize=req.size;
    meminfo.memoryTypeIndex=__builtin_ctz(req.memoryTypeBits);
    ok(vkAllocateMemory(device,&meminfo,nullptr,&t.mem),"memory image");
    ok(vkBindImageMemory(device,t.image,t.mem,0),"bind image");
    VkImageViewCreateInfo view{VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO}; view.image=t.image;
    view.viewType=cube?VK_IMAGE_VIEW_TYPE_CUBE:VK_IMAGE_VIEW_TYPE_2D; view.format=fmt;
    view.subresourceRange={VK_IMAGE_ASPECT_COLOR_BIT,0,uint32_t(levels),0,n};
    ok(vkCreateImageView(device,&view,nullptr,&t.view),"view");
    VkSamplerCreateInfo samp{VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO}; samp.minFilter=samp.magFilter=linear?VK_FILTER_LINEAR:VK_FILTER_NEAREST;
    samp.addressModeU=samp.addressModeV=samp.addressModeW=VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
    samp.mipmapMode=linear?VK_SAMPLER_MIPMAP_MODE_LINEAR:VK_SAMPLER_MIPMAP_MODE_NEAREST;
    samp.maxLod=levels-1;
    ok(vkCreateSampler(device,&samp,nullptr,&t.sampler),"sampler");
    VkImageMemoryBarrier b{VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER}; b.image=t.image; b.subresourceRange=view.subresourceRange;
    b.srcQueueFamilyIndex=b.dstQueueFamilyIndex=VK_QUEUE_FAMILY_IGNORED;
    b.newLayout=VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL; b.dstAccessMask=VK_ACCESS_TRANSFER_WRITE_BIT;
    vkCmdPipelineBarrier(command,VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT,VK_PIPELINE_STAGE_TRANSFER_BIT,0,0,nullptr,0,nullptr,1,&b);
    VkBufferImageCopy cp{};
    for (int lod=0;lod<levels;lod++){
      cp.imageSubresource={VK_IMAGE_ASPECT_COLOR_BIT,uint32_t(lod),0,n};
      cp.imageExtent={w,h,1};
      vkCmdCopyBufferToImage(command,buffers[index].handle,t.image,b.newLayout,1,&cp);
      cp.bufferOffset+=n*w*h*2;
      w/=2;h/=2;
    }
    b.srcAccessMask=VK_ACCESS_TRANSFER_WRITE_BIT; b.dstAccessMask=VK_ACCESS_SHADER_READ_BIT; b.oldLayout=b.newLayout;b.newLayout=VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
    vkCmdPipelineBarrier(command,VK_PIPELINE_STAGE_TRANSFER_BIT,VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,0,0,nullptr,0,nullptr,1,&b);
    VkDescriptorImageInfo di{t.sampler,t.view,b.newLayout};
    VkWriteDescriptorSet wr{VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET};wr.dstSet=set;wr.dstBinding=binding;wr.descriptorCount=1;wr.descriptorType=VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER; wr.pImageInfo=&di;
    vkUpdateDescriptorSets(device,1,&wr,0,nullptr);
  }
  void run(uint32_t width,uint32_t height) {
    init();
    std::cout<<props.deviceName<<" Vulkan compute "<<width<<" x "<<height<<std::endl;
    shader(0,"check.spv");
    auto input_id=input("chords.bin"); auto count=buffers[input_id].size/32;
    auto out_id=buffer(count*32);
    auto set=descriptors({{0,input_id},{1,out_id}});
    VkCommandBufferBeginInfo bi{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
    ok(vkBeginCommandBuffer(command,&bi),"begin");
    texture(set,13,VK_FORMAT_R16_SFLOAT,1024,1024,true,true,"radius.bin",4);
    const char* stage = std::getenv("LIE2_APP");
    const auto bounds = fs::path(stage ? stage : "../app") / "relief" / "limits.bin";
    texture(set,14,VK_FORMAT_R8G8_UNORM,64,64,true,false,bounds.string());
    texture(set,15,VK_FORMAT_R32G32B32A32_SFLOAT,width,height,false,false,"cells.bin");
    dispatch(0,set,count);
    VkMemoryBarrier b{VK_STRUCTURE_TYPE_MEMORY_BARRIER};b.srcAccessMask=VK_ACCESS_SHADER_WRITE_BIT;b.dstAccessMask=VK_ACCESS_HOST_READ_BIT;
    vkCmdPipelineBarrier(command,VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,VK_PIPELINE_STAGE_HOST_BIT,0,1,&b,0,nullptr,0,nullptr);
    ok(vkEndCommandBuffer(command),"end");
    VkSubmitInfo submit{VK_STRUCTURE_TYPE_SUBMIT_INFO};submit.commandBufferCount=1;submit.pCommandBuffers=&command;
    ok(vkQueueSubmit(queue,1,&submit,fence),"submit");
    ok(vkWaitForFences(device,1,&fence,VK_TRUE,60000000000ULL),"wait");
    std::ofstream f("hits.bin",std::ios::binary);
    f.write((char*)buffers[out_id].map,count*32);
    for (auto t:tex) {
      vkDestroySampler(device,t.sampler,nullptr); vkDestroyImageView(device,t.view,nullptr);
      vkDestroyImage(device,t.image,nullptr); vkFreeMemory(device,t.mem,nullptr);
    }
  }
};
int main(int argc,char**argv){Context c; c.run(std::stoi(argv[1]),std::stoi(argv[2]));}
