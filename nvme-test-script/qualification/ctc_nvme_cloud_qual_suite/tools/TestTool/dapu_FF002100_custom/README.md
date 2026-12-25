# Dapu FF002100 firmware helper

These files belong to the model-specific original update package. Use after matching the device identity, approved firmware image and dependencies in defs.

## Files

| Script or file | Purpose | Use |
| --- | --- | --- |
| [update.sh](update.sh) | Dispatches the Dapu device firmware update step. | Use the original tool bundle and its operation argument with the parent firmware workflow. The update changes drive firmware. |
| [defs](defs) | Provides shell definitions for the model-specific update. | Keep beside update.sh in the matching firmware package. |
