#define pr_fmt(fmt) KBUILD_MODNAME ": " fmt

#include <linux/module.h>
#include <linux/highmem.h>
#include <linux/uaccess.h>
#include <linux/page-flags.h>
#include <linux/device.h>
#include <linux/fs.h>
#include <linux/mm.h>
#include <linux/kern_levels.h>

#include <linux/hugetlb.h>

#include <linux/ioctl.h>
#include "kkmmap.h"


/* for displaying driver's name */
static const char s_modname[] = "kkmmap";
/* note static s_major assignment */
static int s_minor;
static int s_scan_major;
static int s_major;
static struct class *s_scan_class;
static struct device *s_scan_device;
/* total bytes of system memory */
static loff_t s_dram_size;

static int mmap_mem(struct file *file, struct vm_area_struct *vma);
static long split_ioctl(struct file *filp, unsigned int cmd, unsigned long arg);

/* 文件操作函数指针 */
const struct file_operations scan_fops = {
	.owner = THIS_MODULE,
	.mmap = mmap_mem,
	.unlocked_ioctl = split_ioctl,
};


static const struct vm_operations_struct mmap_mem_ops = {
	.access = generic_access_phys
};

/**
* 模块初始化：向内核动态申请注册并创建 kkmmap 字符设备
**/
static int __init kkmmap_init(void)
{
	unsigned long num_phy = 0;
	pr_info("Installing '%s' module\n", s_modname);

	/* 获取最大可用物理内存范围 */
	num_phy = get_num_physpages();
	s_dram_size = (loff_t)num_phy << PAGE_SHIFT;
	pr_info("RAM top=%08llX (%llu MB)\n",
	s_dram_size, s_dram_size >> DRAM_SIZE);

	/* s_scan_major = 0 ; 向内核申请可用的设备号 */
	s_major = register_chrdev(s_scan_major, s_modname, &scan_fops);
	if (s_major < 0) {
		pr_err("Unable to get major for '%s' chrdevs\n", s_modname);
		return s_major;
	}
	pr_info("Register chrdev %s ok, major = %d\n", s_modname, s_major);

	/* 创建字符设备 */
	s_scan_class = class_create(THIS_MODULE, s_modname);
	if (IS_ERR(s_scan_class)) {
		pr_err("Create a struct failed'%s'\n", s_modname);
		goto CLASS_ERR;
	}
	s_scan_device = device_create(s_scan_class, NULL,
		MKDEV(s_major, s_minor), NULL, s_modname);
	if (IS_ERR(s_scan_device)) {
		pr_err("Create chrdev '%s' failed\n", s_modname);
		goto DEVICE_ERR;
	}

	pr_info("Installed '%s' module successful\n", s_modname);
	return 0;

CLASS_ERR:
	unregister_chrdev(s_major, s_modname);
	return PTR_ERR(s_scan_class);

DEVICE_ERR:
	class_destroy(s_scan_class);
	unregister_chrdev(s_major, s_modname);
	return PTR_ERR(s_scan_device);
}

/**
* 模块销毁：销毁注册的字符设备
**/
static void __exit kkmmap_exit(void)
{
	device_unregister(s_scan_device);
	class_destroy(s_scan_class);
	unregister_chrdev(s_major, s_modname);
	pr_info("Removing '%s' module successful\n", s_modname);
}

/**
* 模块映射：分配内存页
**/
static int mmap_mem(struct file *file, struct vm_area_struct *vma)
{
	size_t size = vma->vm_end - vma->vm_start;

	vma->vm_ops = &mmap_mem_ops;
	/* Remap-pfn-range will mark the range VM_IO */
	if (remap_pfn_range(vma,
				vma->vm_start,
				vma->vm_pgoff,
				size,
				vma->vm_page_prot)) {
		return -EAGAIN;
	}
	return 0;
}
/**
* 模块映射：判断是否为大页
**/
int get_huge_info(struct ioctl_data *st_data)
{
	struct page *pp;
	struct page *page;
	unsigned long page_number = 0;
	unsigned long page_indent = 0;

	/* 不能读取超过内存大小的数据 */
	if (st_data->pos >= s_dram_size) {
		return -1;
	}

	/* 求出在该页面页号和偏移 */
	page_number = st_data->pos / PAGE_SIZE;
	page_indent = st_data->pos % PAGE_SIZE;

	/* 判断地址是否非法 */
	if (!pfn_valid(page_number)) {
		pr_err("MCE %#lx: memory outside kernel control\n",
				page_number);
		return -1;
	}

	/* 映射出页号 */
	pp = pfn_to_page(page_number);
	page = compound_head(pp);

	/* 判断是否为大页 */
	if (PageHuge(page)) {
		st_data->ret = 1;
		return 0;
	} else {
		return -1;
	}
}

/**
* 模块映射：获取大页的首地址
**/
int get_huge_head(struct ioctl_data *st_data)
{
	struct page *pp;
	struct page *page;
	unsigned long page_number = 0;
	unsigned long page_indent = 0;
	/* 大页的首地址 */
	u64 pfn = 0;

	/* 不能读取超过内存大小的数据 */
	if (st_data->pos >= s_dram_size) {
		return -1;
	}

	/* 求出在该页面页号和偏移 */
	page_number = st_data->pos / PAGE_SIZE;
	page_indent = st_data->pos % PAGE_SIZE;

	/* 判断地址是否非法 */
	if (!pfn_valid(page_number)) {
		pr_err("MCE %#lx: memory outside kernel control\n",
				page_number);
		return -1;
	}

	/* 映射出页号 */
	pp = pfn_to_page(page_number);
	page = compound_head(pp);

	/* 判断是否为大页，如果是，返回大页首地址 */
	if (PageHuge(page)) {
		pfn = page_to_pfn(page) * PAGE_SIZE;
		st_data->ret = pfn;
		return 0;
	} else {
		return -1;
	}
}

/**
* 模块映射：用于外部传入不同参数执行不同函数
**/
static long split_ioctl(struct file *filp, unsigned int cmd, unsigned long arg)
{
	int ret = 0;
	struct ioctl_data st_data;

	/* 检查设备类型 */
	if (_IOC_TYPE(cmd) != IOC_MAGIC) {
		pr_err("[%s] command type [%c] error!\n",
			__func__, _IOC_TYPE(cmd));
		return -ENOTTY;
	}

	/* 检查序数 */
	if (_IOC_NR(cmd) > IOC_MAXNR) {
		pr_err("[%s] command numer [%d] exceeded!\n",
			__func__, _IOC_NR(cmd));
		return -ENOTTY;
	}
	/* 检查访问模式 */
	if (_IOC_DIR(cmd) & _IOC_READ)
		ret = !access_ok((void __user *)arg, _IOC_SIZE(cmd));
	else if (_IOC_DIR(cmd) & _IOC_WRITE)
		ret = !access_ok((void __user *)arg, _IOC_SIZE(cmd));
	if (ret) {
		return -EFAULT;
	}

	/* 将用户空间数据拷贝到内核空间以作判断 */
	ret = copy_from_user(&st_data,
		(struct ioctl_data __user *)arg, sizeof(st_data));
	if (copy_from_user(&st_data,
		(struct ioctl_data __user *)arg, sizeof(st_data))) {
		pr_err("[%s] copy_from_user failed\n", __func__);
		return -EFAULT;
	}
	/* 判断是否为大页及大页的起始地址 */
	switch (cmd) {
	case IS_HUGE:
		ret = get_huge_info(&st_data);
		break;
	case GET_HEAD_PAGE:
		ret = get_huge_head(&st_data);
		break;
	default:
		// return -1;
		pr_err("[%s] unsupported command 0x%x\n", __func__, cmd);
		return -ENOTTY;
	}
	if (ret == 0) {
		// ret = copy_to_user((struct ioctl_data __user *)arg,
		// 	&st_data, sizeof(st_data));
		if (copy_to_user((struct ioctl_data __user *)arg,
		 	&st_data, sizeof(st_data))) {
			pr_err("[%s] copy_to_user failed\n", __func__);
			return -EFAULT;
    	}
	}
	return ret;
}

MODULE_LICENSE("GPL");
module_init(kkmmap_init);
module_exit(kkmmap_exit);
