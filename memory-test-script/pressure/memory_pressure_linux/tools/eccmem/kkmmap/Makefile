
ifneq ($(KERNELRELEASE),)
obj-m := kkmmap.o

else
KDIR := /lib/modules/$(shell uname -r)/build
PWD := $(shell pwd)
MODULES_DIR := $(PWD)/../modules

default:
	$(MAKE) -C $(KDIR) SUBDIRS=$(PWD) modules
	@mkdir -p $(MODULES_DIR)
	@cp -f $(PWD)/kkmmap.ko $(MODULES_DIR)/
	rm -r -f .tmp_versions *.mod.c .*.cmd *.o *.symvers

clean:
	rm -r -f .tmp_versions *.mod.c .*.cmd *.o *.symvers *.ko
	rm -f $(MODULES_DIR)/kkmmap.ko

endif
