/*
 * ddc-probe — ControlMo 的 DDC/CI 只读探针
 *
 * 用途：在 Apple Silicon Mac 上检查外接显示器是否支持 DDC/CI，以及支持哪些
 *      VCP（Virtual Control Panel）控制码。只读，不会改变显示器状态。
 *
 * 背景：ControlMo 早期因为"显示器返回全零"而放弃了 DDC 方案（见 README），
 *      但那一结论通常由三个原因造成：走的是内置 HDMI 口、读取前没有等待
 *      50ms、以及没有做校验和/重试。本探针按 MonitorControl / m1ddc 的
 *      成熟实现（DCPAVServiceProxy → IOAVServiceCreateWithService）复现，
 *      用来判定某台机器/某台显示器到底能不能用 DDC。
 *
 * 编译：clang -O2 -o /tmp/ddc-probe scripts/ddc-probe.c \
 *           -framework IOKit -framework CoreFoundation
 * 运行：/tmp/ddc-probe            # 列出所有外接显示器支持的常用 VCP
 *      /tmp/ddc-probe -v         # 额外打印原始回复字节，便于排查
 *
 * 注意：IOAVService* 是 Apple Silicon 上的私有符号，这里通过 dlsym 动态查找，
 *      避免把私有符号写死进链接产物。App Store 不可用，签名分发可用。
 */

#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>

typedef void *IOAVServiceRef;
typedef IOAVServiceRef (*IOAVServiceCreateWithServiceFn)(CFAllocatorRef, io_service_t);
typedef IOReturn (*IOAVServiceWriteI2CFn)(IOAVServiceRef, uint32_t, uint32_t, void *, uint32_t);
typedef IOReturn (*IOAVServiceReadI2CFn)(IOAVServiceRef, uint32_t, uint32_t, void *, uint32_t);

/* DDC/CI 在 Apple Silicon 上的固定地址（与 MonitorControl 保持一致） */
#define DDC_CHIP_ADDRESS 0x37 /* 7-bit 地址，写入时左移一位由 IOAVService 处理 */
#define DDC_DATA_ADDRESS 0x51
#define DDC_REPLY_LENGTH 11

static IOAVServiceWriteI2CFn gWrite = NULL;
static IOAVServiceReadI2CFn gRead = NULL;
static int gVerbose = 0;

static uint8_t ddcChecksum(uint8_t seed, const uint8_t *data, int start, int end)
{
    uint8_t sum = seed;
    for (int i = start; i <= end; i++) {
        sum ^= data[i];
    }
    return sum;
}

/*
 * 读一个 VCP：先发 Get VCP Feature 请求，等待 50ms 再读 11 字节回复。
 * 回复格式：0x6E 0x88 0x02 <result> <vcp> <type> <maxH> <maxL> <curH> <curL> <checksum>
 * 校验：前 10 字节异或 0x50 应等于第 11 字节。
 */
static int ddcReadVCP(IOAVServiceRef service, uint8_t vcp, uint16_t *current, uint16_t *maximum)
{
    uint8_t packet[5];
    uint8_t reply[DDC_REPLY_LENGTH] = {0};

    packet[0] = 0x80 | 2; /* 0x82：请求，长度位 */
    packet[1] = 1;        /* 数据长度 */
    packet[2] = vcp;      /* Get VCP Feature */
    packet[3] = 0;
    packet[4] = ddcChecksum(DDC_CHIP_ADDRESS << 1, packet, 0, 3);

    for (int attempt = 0; attempt < 5; attempt++) {
        /* 连续写两次是 MonitorControl 验证过的稳定做法 */
        for (int i = 0; i < 2; i++) {
            usleep(10000);
            IOReturn wr = gWrite(service, DDC_CHIP_ADDRESS, DDC_DATA_ADDRESS, packet, sizeof(packet));
            if (wr != kIOReturnSuccess && gVerbose) {
                printf("    write failed: 0x%08x\n", wr);
            }
        }

        usleep(50000); /* 关键：显示器需要时间准备回复 */
        memset(reply, 0, sizeof(reply));
        IOReturn rr = gRead(service, DDC_CHIP_ADDRESS, 0, reply, sizeof(reply));
        if (rr != kIOReturnSuccess) {
            if (gVerbose) {
                printf("    read failed: 0x%08x\n", rr);
            }
            usleep(20000);
            continue;
        }

        uint8_t expected = ddcChecksum(0x50, reply, 0, DDC_REPLY_LENGTH - 2);
        if (expected == reply[DDC_REPLY_LENGTH - 1] && reply[2] == 0x02) {
            *maximum = (uint16_t)(reply[6] << 8 | reply[7]);
            *current = (uint16_t)(reply[8] << 8 | reply[9]);
            return 1;
        }

        if (gVerbose) {
            printf("    bad reply:");
            for (int i = 0; i < DDC_REPLY_LENGTH; i++) {
                printf(" %02x", reply[i]);
            }
            printf(" (checksum %02x, expected %02x)\n", reply[DDC_REPLY_LENGTH - 1], expected);
        }
        usleep(20000);
    }
    return 0;
}

static void collectExternalServices(IOAVServiceCreateWithServiceFn create,
                                    IOAVServiceRef *services, int *count, int capacity)
{
    io_iterator_t iterator = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault,
                                     IOServiceMatching("DCPAVServiceProxy"),
                                     &iterator) != KERN_SUCCESS) {
        return;
    }

    io_service_t service;
    while (*count < capacity && (service = IOIteratorNext(iterator))) {
        char location[64] = "";
        CFTypeRef value = IORegistryEntryCreateCFProperty(service, CFSTR("Location"),
                                                          kCFAllocatorDefault, 0);
        if (value && CFGetTypeID(value) == CFStringGetTypeID()) {
            CFStringGetCString(value, location, sizeof(location), kCFStringEncodingUTF8);
        }
        if (value) {
            CFRelease(value);
        }

        if (strcmp(location, "External") == 0) {
            IOAVServiceRef avService = create(kCFAllocatorDefault, service);
            if (avService) {
                services[(*count)++] = avService;
            }
        }
        IOObjectRelease(service);
    }
    IOObjectRelease(iterator);
}

int main(int argc, char **argv)
{
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-v") == 0 || strcmp(argv[i], "--verbose") == 0) {
            gVerbose = 1;
        }
    }

    void *iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
    if (!iokit) {
        fprintf(stderr, "无法加载 IOKit\n");
        return 1;
    }

    IOAVServiceCreateWithServiceFn create =
        (IOAVServiceCreateWithServiceFn)dlsym(iokit, "IOAVServiceCreateWithService");
    gWrite = (IOAVServiceWriteI2CFn)dlsym(iokit, "IOAVServiceWriteI2C");
    gRead = (IOAVServiceReadI2CFn)dlsym(iokit, "IOAVServiceReadI2C");

    if (!create || !gWrite || !gRead) {
        fprintf(stderr, "IOAVService* 符号缺失，此 macOS 版本可能不再支持 DDC/CI\n");
        return 1;
    }

    IOAVServiceRef services[8] = {0};
    int count = 0;
    collectExternalServices(create, services, &count, 8);

    if (count == 0) {
        printf("未找到外部 DDC 通道（DCPAVServiceProxy Location=External）。\n");
        printf("可能原因：显示器走内置 HDMI 口、通过扩展坞转接、或当前无外接显示器。\n");
        return 2;
    }

    static const struct {
        uint8_t code;
        const char *name;
    } vcps[] = {
        {0x10, "亮度 luminance"},
        {0x12, "对比度 contrast"},
        {0x62, "音量 volume"},
        {0x60, "输入源 input"},
        {0x14, "色彩预设 color preset"},
        {0xD6, "电源模式 power"},
        {0x87, "锐度 sharpness"},
        {0x16, "红增益 red gain"},
        {0x18, "绿增益 green gain"},
        {0x1A, "蓝增益 blue gain"},
    };

    int answered = 0;
    for (int i = 0; i < count; i++) {
        printf("== 外接显示器 #%d ==\n", i + 1);
        for (size_t v = 0; v < sizeof(vcps) / sizeof(vcps[0]); v++) {
            uint16_t current = 0;
            uint16_t maximum = 0;
            if (ddcReadVCP(services[i], vcps[v].code, &current, &maximum)) {
                printf("  VCP 0x%02X %-22s 当前 %5u / 最大 %5u\n",
                       vcps[v].code, vcps[v].name, current, maximum);
                answered++;
            } else {
                printf("  VCP 0x%02X %-22s 无回复（不支持或读取超时）\n",
                       vcps[v].code, vcps[v].name);
            }
        }
    }

    printf("\n结论：%d 个 VCP 有有效回复。", answered);
    printf(answered > 0 ? " DDC/CI 可用，可以做硬件级亮度/音量/输入源控制。\n"
                        : " DDC/CI 不可用，只能走软件调光或 DPMS。\n");
    return answered > 0 ? 0 : 3;
}
