# Single NVMe FIO pressure and plots

Use the pressure workflow with the assigned namespace and monitoring tools, then plot the saved data following the drawing guide.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [nvme_fio_stress.sh](nvme_fio_stress.sh) | Runs the device stress workload and writes FIO output used by monitoring. | Review the target, workload and duration in the script before using it on the test host. |
| [get_speed.sh](get_speed.sh) | Extracts throughput information for the plotting pipeline. | Run as the drawing guide directs against the matching FIO output. |
| [get_temp.sh](get_temp.sh) | Samples or extracts drive temperature for the stress evidence. | Use the matching drive and result logs described by the drawing guide. |
| [temp_format.sh](temp_format.sh) | Converts collected temperature data to the plotting format. | Run on the temperature logs using the drawing instructions. |
| [my_fio_generate_plots](my_fio_generate_plots) | Renders workload results from FIO log inputs. | Run with the saved log set and the plotting tools described in the drawing guide. |
| [temp_generate_plots](temp_generate_plots) | Renders temperature plots from the formatted records. | Run after the temperature conversion step using the same output directory. |

## References

- [Original workflow and plotting usage](fio_drawing_usage.txt)
