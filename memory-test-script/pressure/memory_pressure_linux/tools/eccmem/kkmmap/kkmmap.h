#ifndef __SFMMAP_H__
#define __SFMMAP_H__


/* 定义设备类型 */
#define IOC_MAGIC 'c'

/* 判断是否为大页 */
#define IS_HUGE _IOW(IOC_MAGIC, 1, struct ioctl_data)

/* 如果为大页，获取大页的起始地址 */
#define GET_HEAD_PAGE _IOR(IOC_MAGIC, 2, struct ioctl_data)

#define IOC_MAXNR 3

#define DRAM_SIZE 20

typedef unsigned long long u64;

/* 用于存放参数数据的结构体 */
/* 第一个参数为传给驱动的物理地址*/
/* 第二个参数为接收驱动返回结果*/
struct ioctl_data {
	unsigned long long int pos;
	unsigned long long int ret;
};

#endif
