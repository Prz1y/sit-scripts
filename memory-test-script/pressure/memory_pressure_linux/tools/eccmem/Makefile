ifneq ($(KERNELRELEASE),)
obj-m := kkmmap.o
kkmmap-objs := kkmmap/kkmmap.o

else
KDIR := /lib/modules/$(shell uname -r)/build
PWD := $(shell pwd)
MODULES_DIR := $(PWD)/modules
LOG_DIR := $(PWD)/log

make:
	$(MAKE) -C $(KDIR) M=$(PWD)/kkmmap modules
	@mkdir -p $(MODULES_DIR)
	@cp -f $(PWD)/kkmmap/kkmmap.ko $(MODULES_DIR)/
	rm -rf $(PWD)/kkmmap/.tmp_versions $(PWD)/kkmmap/*.mod.c $(PWD)/kkmmap/.*.cmd $(PWD)/kkmmap/*.o $(PWD)/kkmmap/*.symvers

install:make
	@echo "开始安装内核模块..."
	@if [ ! -f $(MODULES_DIR)/kkmmap.ko ]; then \
		echo "错误: 内核模块未编译，请先执行 make"; \
		exit 1; \
	fi
	
	@echo "检查内核模块是否已加载..."
	@if lsmod | grep -q kkmmap; then \
		echo "内核模块已加载，跳过安装"; \
	else \
		echo "正在加载内核模块..."; \
		sudo insmod $(MODULES_DIR)/kkmmap.ko; \
		if [ $$? -eq 0 ]; then \
			echo "内核模块加载成功"; \
		else \
			echo "错误: 内核模块加载失败"; \
			exit 1; \
		fi \
	fi
	
	@echo "开始安装Python依赖..."
	@pip3 install --ignore-installed PyYAML -i https://pypi.tuna.tsinghua.edu.cn/simple/ --trusted-host pypi.tuna.tsinghua.edu.cn
	@pip3 install -r requirements.txt -i https://pypi.tuna.tsinghua.edu.cn/simple/ --trusted-host pypi.tuna.tsinghua.edu.cn
	@echo "Python依赖安装完成"

clean:
	@echo "正在清理内核模块编译文件..."
	@rm -rfv $(PWD)/kkmmap/.tmp_versions $(PWD)/kkmmap/*.mod.c $(PWD)/kkmmap/.*.cmd $(PWD)/kkmmap/*.o $(PWD)/kkmmap/*.symvers $(PWD)/kkmmap/*.ko | sed 's/^removed/删除: /'
	@rm -fv $(MODULES_DIR)/kkmmap.ko | sed 's/^removed/删除: /'
	
	@echo ""
	@echo "正在清理Python编译文件..."
	@find $(PWD) -type f -name "*.pyc" -print -delete | sed 's/^/删除: /'
	
	@# 清理__pycache__目录并打印删除信息
	@find $(PWD) -type d -name "__pycache__" -print0 | while read -d $$'\0' dir; do echo "删除目录: $$dir"; rm -rf "$$dir"; done
	
	@echo ""
	@echo "正在清理日志文件..."
	@if [ -d "$(LOG_DIR)" ]; then \
		find $(LOG_DIR) -mindepth 1 -maxdepth 1 -exec echo "删除: {}" \; -exec rm -rf {} \; ; \
		echo "已清空log目录"; \
	else \
		echo "log目录不存在，跳过清理"; \
	fi

	@echo ""
	@echo "清理完成！"

endif
