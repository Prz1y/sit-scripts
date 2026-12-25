# 7.68 TB evidence and workbook helpers

These scripts consume the recorded case results and workbooks in the original project layout. Check their input and workbook destinations before a write.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [finalize_workbook.py](finalize_workbook.py) | Builds the final workbook entries from stored case outcomes. | Run from the intended project context with the required Python workbook dependency and collected inputs. |
| [screenshots.py](screenshots.py) | Prepares the case screenshots from stored command output. | Supply or configure the case evidence and image locations expected by the script. |
| [update_results.mjs](update_results.mjs) | Updates the case workbook using the recorded outcomes data. | Use the configured Node/workbook environment and confirm the destination workbook before saving. |
| [verify_previews.mjs](verify_previews.mjs) | Reviews the expected worksheet previews after the update. | Use it in the same project context with the matching workbook and preview inputs. |
