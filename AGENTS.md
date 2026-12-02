# ClickUp and GitHub workflow

- Before task work, load the ClickUp task and routing skills, read `.clickup/project.json`, and verify the task and repository. Use the official ClickUp connection and `gh` for GitHub unless the user selects another approved setup.
- Create every new ClickUp task for this project as a direct subtask of the root in `.clickup/project.json`. Read the roadmap, existing subtasks and linked GitHub discussion first. Reuse existing subtasks and verify a GitHub target before creating a new one.
- Open an implementation pull request against the configured base branch. Link the pull request to its corresponding ClickUp subtask in both directions. Record meaningful progress and verification in the subtask.
- Move ready work to `in review`. Mark it `done` only after acceptance, merge into the configured base, and successful checks on the latest pull request commit. Record the pull request URL, commit ID, check results, and acceptance evidence in ClickUp. A roadmap status or a local test pass does not replace these checks.
