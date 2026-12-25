# -*-coding:utf-8 -*-
import argparse
import os
import json
import csv
from collections import OrderedDict


def key_add(key, value, result):
    if isinstance(value, dict):
        for k, v in value.items():
            keystr = key + "." + k
            key_add(keystr, v, result)
    else:
        result.append((key, value))


def parse_fio_json(json_file):
    with open(json_file, 'r') as file:
        data = json.load(file, object_pairs_hook=OrderedDict)

        result_list = {}
        for job in data['jobs']:
            result = OrderedDict()
            # General information
            result['filename'] = os.path.basename(json_file)
            result['fio_version'] = data['fio version']
            result['timestamp'] = data['timestamp']
            result['time'] = data['time']

            # Global options
            global_options = data['global options']
            prefix = "global_options."
            for key, value in global_options.items():
                result[prefix + key] = value

            # Job specific data
            result['jobname'] = job['jobname']
            job_fields = ['read', 'write', 'trim', 'usr_cpu', 'sys_cpu', 'ctx', 'majf', 'minf', 'iodepth_level']
            res = []
            for field in job_fields:
                key_add(field, job[field], res)
            result.update(dict(res))
            result_list[job['jobname']] = result

        return result_list


def parse_all_fio_results(directory):
    all_results = {}
    for root, _, files in os.walk(directory):
        for file in files:
            if file.endswith(".json"):
                file_path = os.path.join(root, file)
                fio_results = parse_fio_json(file_path)
                all_results.update(fio_results)
    return all_results


def write_cmp_results(cmp_results):
    fieldnames = ["job_name", "file_name", "Key", "Current_value", "Baseline_value", "Percent", 'Result']
    with open("./comparison_results.csv", 'wb') as csvfile:
        writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
        writer.writeheader()
        job_names = cmp_results.keys()
        job_names.sort()
        for jobname in job_names:
            for index, item in enumerate(cmp_results[jobname]["item"]):
                if not item["Key"].endswith('.iops'):
                    continue
                row = {"Key": item["Key"], "Current_value": item["Current_value"],
                       "Baseline_value": item["Baseline_value"], "Percent": item["Percent"], "Result": item["Result"],
                       "job_name": jobname, "file_name": cmp_results[jobname]["filename"]}
                # if index == 0:
                writer.writerow(row)
    print "Results written to ./comparison_results.csv"


def compare_fio_results(current_results, baseline_results):
    if baseline_results is None:
        return True
    pass_flag = True
    avg_read_percentage = 0
    avg_write_percentage = 0
    read_task_cnt = 0
    write_task_cnt = 0
    comparison = OrderedDict()
    for jobname in current_results.keys():
        cmp_item_list = []
        filename = current_results[jobname]['filename']
        comparison[jobname] = {}
        comparison[jobname]["filename"] = filename
        for rw in ['read', 'write']:
            for key, current_value in current_results[jobname].iteritems():
                cmp_detail_dict = {}
                if key.startswith("{}.".format(rw)) and key in baseline_results[jobname]:
                    baseline_value = baseline_results[jobname][key]
                    # 如果baseline值为0，忽略比较
                    if not isinstance(baseline_value, (int, float, complex)):
                        continue
                    if baseline_value == 0:
                        continue
                    if not ('bw' in key or 'iops' in key or 'mean' in key):
                        continue
                    # 计算当前值是否达到基准的80%
                    if current_value >= 0.80 * baseline_value:
                        res = "PASS"
                    else:
                        res = "FAIL"
                        pass_flag = False

                    percentage = round((float(current_value) / float(baseline_value)) * 100, 2)
                    cmp_detail_dict['Percent'] = str(percentage) + "%"
                    cmp_detail_dict["Baseline_value"] = baseline_value
                    cmp_detail_dict["Current_value"] = current_value
                    cmp_detail_dict["Key"] = key
                    cmp_detail_dict["Result"] = res
                    cmp_item_list.append(cmp_detail_dict)
                    if rw == 'read':
                        avg_read_percentage += percentage
                        read_task_cnt += 1
                    else:
                        avg_write_percentage += percentage
                        write_task_cnt += 1
        comparison[jobname]["item"] = cmp_item_list
    write_cmp_results(comparison)
    if not pass_flag:
        with open("comparison_results", "w") as file:
            file.write("Comparison Results:\n")
            file.write(json.dumps(comparison, indent=4))
        with open("comparisons_fail", "w") as file:
            file.write("Comparison Percentage Results:\n")
            file.write("Read: {} ".format(avg_read_percentage / read_task_cnt))
            file.write("Write: {} ".format(avg_write_percentage / write_task_cnt))
    else:
        with open("comparison_results", "w") as file:
            file.write("All TESTS PASS\n")
        with open("comparisons_success", "w") as file:
            file.write("Comparison Percentage Results:\n")
            file.write("Read: {} ".format(avg_read_percentage / read_task_cnt))
            file.write("Write: {} ".format(avg_write_percentage / write_task_cnt))

    return pass_flag


def save_to_csv(results, output_file):
    if not results:
        print("No data to save.")
        return

    # Define fieldnames in the desired order
    fieldnames = results[results.keys()[0]].keys()
    fieldnames.extend(['global_options.rwmixread', 'global_options.write_lat_log', 'global_options.write_iops_log'])

    with open(output_file, 'wb') as csvfile:
        writer = csv.DictWriter(csvfile, fieldnames=fieldnames, extrasaction='ignore')

        writer.writeheader()
        for result in results:
            writer.writerow(results[result])


def test_compare_fio_results(base_dir, curr_dir):
    if not os.path.exists(curr_dir) or not os.path.exists(base_dir):
        print ("Compare Failed, Invalid directory path")
        return

    curr_results = parse_all_fio_results(curr_dir)
    # 执行baseline比较的逻辑
    baseline_result = parse_all_fio_results(base_dir)
    compare_fio_results(curr_results, baseline_result)


def main():
    parse = argparse.ArgumentParser()
    parse.add_argument("-b", "--baseline", help="baseline directory", type=str, required=True)
    parse.add_argument("-c", "--current", help="current directory", type=str, default="../results/performance")
    parse.add_argument("-t", "--type", action='store_true', help="default cmp result with baseline")
    args = parse.parse_args()

    if args.type:
        results_fio = parse_all_fio_results(args.current)
        output_file_path = 'fio_results.csv'
        save_to_csv(results_fio, output_file_path)
        print("Results have been saved to {}".format(output_file_path))
        exit()
    test_compare_fio_results(args.baseline, args.current)


if __name__ == "__main__":
    main()
