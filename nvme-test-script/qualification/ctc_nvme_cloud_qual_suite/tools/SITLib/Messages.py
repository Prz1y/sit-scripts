import os

def print_colored(message, color_code="31", bold=False):
    """
    打印带有颜色和可选加粗的消息。
    color_code: 颜色代码，默认红色（31）
    bold: 是否加粗，默认为False
    """
    BOLD = "\033[1m" if bold else ""
    COLOR = f"\033[{color_code}m"
    RESET = "\033[0m"
    print(f"{BOLD}{COLOR}{message}{RESET}")

def get_split_by_LF(text):
    """
    将传入的字符串按换行分割返回列表
    :param text:
    :return:
    """
    return [i.strip() for i in text.split('\n') if i.strip()]

def write_json_string(json_data):
    """_summary_

    Args:
        json_data (_type_): _description_
    """
    file = os.path.join(LOG_PATH, "result.json")
    if not os.path.isfile(file):
        json_result = [json_data]
    else:
        with open(file=file, mode="r", encoding="utf-8") as f:
            json_result = json.load(f)
        json_result.append(json_data)
    with open(file=file, mode="w", encoding="utf-8") as fp:
        json.dump(json_result, fp, indent=2, ensure_ascii=False)


def read_json_string(result_path=None):
    """从result.json文件中读取json数据
    """
    json_data = None
    if result_path:
        file = os.path.join(result_path, "result.json")
    else:
        file = os.path.join(LOG_PATH, "result.json")
    if os.path.isfile(file):
        with open(file=file, mode="r", encoding="utf-8") as f:
            json_data = json.load(f)
    return json_data


def banner(msg):
    line = "#====================================================================#"
    line_1 = "#                                                                    #"
    x = int((len(line) - len(msg) - 2) / 2)
    tmp_str = "#"
    for i in range(x):
        tmp_str = tmp_str + " "

    tmp_str = tmp_str + msg
    for i in range(x):
        tmp_str = tmp_str + " "
    print("")
    print('\033[32;1m%s\033[0m' % (line))
    print('\033[32;1m%s\033[0m' % (line_1))
    print('\033[32;1m%s\033[0m' % (tmp_str))
    print('\033[32;1m%s\033[0m' % (line_1))
    print('\033[32;1m%s\033[0m' % (line))
    print("")

def write_log(info, file):
    """写入信息到文件内

    Args:
        info (_type_): _description_
        file (_type_): _description_
    """
    if isinstance(info,list):
        msg_info_list = info
    else:
        msg_info_list = get_split_by_LF(info)
    with open(file, "a+") as f:
        for msg in msg_info_list:
            f.write(f"{msg}\n")

def print_colored(message, color_code="31", bold=False):
    """
    打印带有颜色和可选加粗的消息。
    color_code: 颜色代码，默认红色（31）
    bold: 是否加粗，默认为False
    """
    BOLD = "\033[1m" if bold else ""
    COLOR = f"\033[{color_code}m"
    RESET = "\033[0m"
    print(f"{BOLD}{COLOR}{message}{RESET}")