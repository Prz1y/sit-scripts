# -*- coding: utf-8 -*-
"""
# =============================================================================
#
# Author: liyl11  liyl11@cancon.com.cn
#
# Last modified: 2025-07-23 10:20
#
# Filename: cmder.py
#
# Description:
#
# =============================================================================
"""

from oslo_concurrency import processutils
from libcommon.config import logger


def shell_execute(cmd):
    """
    执行cmd命令
    :param cmd:
    :return:
    """
    try:
        (std_out, _) = processutils.execute(*cmd)
    except processutils.ProcessExecutionError as error:
        logger.error('exec cmd:%s failed, err:%s' % (str(cmd), error))
        return None
    return std_out
