#include <stdio.h>
#include <stdlib.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#include <stdint.h>
#include <errno.h>
#include <string.h>

void scan_memory(const char* device, uint64_t start, uint64_t end) {
    int fd = open(device, O_RDONLY);
    if (fd < 0) {
        fprintf(stderr, "无法打开设备 %s: %s\n", device, strerror(errno));
        exit(EXIT_FAILURE);
    }

    size_t size = end - start + 1;
    printf("正在扫描 %s (0x%lx - 0x%lx, 大小: %zu 字节)\n", 
           device, start, end, size);

    uint8_t *mem = mmap(NULL, size, PROT_READ, MAP_SHARED, fd, start);
    
    if (mem == MAP_FAILED) {
        fprintf(stderr, "内存映射失败: %s\n", strerror(errno));
        close(fd);
        exit(EXIT_FAILURE);
    }

    printf("开始逐字节扫描...\n");
    printf("当前地址    | 状态\n");
    printf("-------------------\n");

    for (uint64_t offset = 0; offset < size; offset++) {
        uint64_t current_addr = start + offset;
        
        // 每4KB打印一次进度
        if (offset % 0x1000 == 0) {
            printf("0x%08lx  | 扫描中...\r", current_addr);
            fflush(stdout);
        }

        // 尝试读取字节
        volatile uint8_t value = mem[offset];
        (void)value; // 防止编译器优化掉读取操作
    }

    munmap(mem, size);
    close(fd);
    printf("\n扫描完成，所有地址均可读\n");
}

void print_usage(const char* prog_name) {
    printf("物理内存扫描工具\n");
    printf("用法: %s <设备路径> <起始地址(16进制)> <结束地址(16进制)>\n", prog_name);
    printf("示例:\n");
    printf("  %s /dev/sfmmap 0x100000 0x200000\n", prog_name);
    printf("  %s /dev/mem 0x00000000 0x00FFFFFF\n", prog_name);
}

int main(int argc, char *argv[]) {
    if (argc != 4) {
        print_usage(argv[0]);
        return EXIT_FAILURE;
    }

    const char* device = argv[1];
    uint64_t start = strtoul(argv[2], NULL, 16);
    uint64_t end = strtoul(argv[3], NULL, 16);

    if (start >= end) {
        fprintf(stderr, "错误: 起始地址 (0x%lx) 必须小于结束地址 (0x%lx)\n", start, end);
        return EXIT_FAILURE;
    }

    scan_memory(device, start, end);
    return EXIT_SUCCESS;
}
