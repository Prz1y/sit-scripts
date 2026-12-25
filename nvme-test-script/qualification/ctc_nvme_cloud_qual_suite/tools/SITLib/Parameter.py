import sys
import os

def is_binary():
    """
    判断当前脚本是否为二进制文件。
    如果通过PyInstaller打包为二进制文件运行，sys.frozen会被设置。
    """
    return getattr(sys, 'frozen', False)

def get_script_path():
    """
    获取当前脚本的路径，无论是源代码运行还是二进制文件运行。
    """
    if is_binary():
        # 如果是二进制文件，获取二进制文件的路径
        return os.path.dirname(os.path.abspath(sys.executable))
    else:
        # 如果是源代码运行，获取当前脚本的路径
        return os.path.dirname(os.path.abspath(__file__))

CUR_PATH = get_script_path()
UPPER_PATH = os.path.abspath(os.path.join(CUR_PATH, ".."))
TOOL_PATH = os.path.join(UPPER_PATH, "TestTool")
LOG_PATH = os.path.join(UPPER_PATH, "TestLog")
LIB_PATH = os.path.join(UPPER_PATH, "SITLib")
FW_TOOL = os.path.join(UPPER_PATH, "fw")

# from SITLib.Mylogger import MyTxtLogger

# logger = MyTxtLogger()

for log_path in [LOG_PATH]:
    if not os.path.exists(log_path):
        os.mkdir(log_path)

RED = '91'
GREEN = '92'
YELLOW = '93'