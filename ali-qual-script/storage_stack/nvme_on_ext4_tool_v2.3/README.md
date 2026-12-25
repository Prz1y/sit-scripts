本工具设计/使用/说明文档：[《NVMe SSD on Ext4 单机测试工具技术方案》](https://aliyuque.antfin.com/jiahaolan.jhl/kb/kamnu3nrkwv9erqr?singleDoc#)

## Repository usage

Run filesystem performance or stability against a case-compatible NVMe drive using the Python 2 front end, kernel profile and platform baseline. The current tree holds the source, case files and baselines. Obtain the matching original tools bundle for runtime prerequisites.

### How to use

From the scripts directory use `python2 run_test.py --config <config-file> -b <hygon-or-intel-or-kunpeng>` after checking the profile's directory, device and destructive setup requirements. The scripts guide lists the roles of the parser, precheck and case generator.

### Subdirectories

- [Ext4 reference JSON baselines](baseline/README.md)
- [Ext4 runner and configuration](scripts/README.md)
