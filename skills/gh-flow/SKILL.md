---
name: gh-flow
description: Use when opening a GitHub pull request, naming an issue-linked branch, or creating or updating a GitHub issue.
---

# GitHub workflow

## Open a pull request or name an issue-linked branch

1. Before opening a PR, check the user's instructions and available branch or repository context for the related issue. If the user has confirmed there is no related issue, open the PR using the repository's naming conventions and go to step 5. Otherwise, ask which issue applies if the relationship is unclear, or which issue should drive naming if several apply. Verify the selected issue in its own repository.
2. Resolve the project's established three-character uppercase code from repository or Project instructions or a previously confirmed value. Ask for the code if it is missing or ambiguous. Use the actual GitHub issue number, zero-padded to at least three digits, and preserve all digits for issue numbers of 1000 or more.
3. Use `[<PROJECT>-<ISSUE>] - <brief description>` for the PR title and `feature/<PROJECT>-<ISSUE>_<brief-description>` for the issue-linked branch. Write the branch description in lowercase kebab case. For project `ABC` and issue #7, use `[ABC-007] - Add project status checks` and `feature/ABC-007_add-project-status-checks`. If an existing published branch needs a new name, ask before replacing or deleting it.
4. Reference the issue in the PR body. For an issue in a different repository, use `owner/repo#number` or the full issue URL. Use a closing keyword only if merging should close the issue and the PR targets the default branch.
5. After opening a PR, verify its title and head branch. If it has a related issue, also verify the issue reference. Report any field that could not be saved or verified.

## Create or update an issue

1. Resolve the target Project and intended changes from the user's request and GitHub context. For an existing issue, read its current Project membership, status, labels, type, and links. Check the available Project Status options, repository labels, and issue types. Ask focused questions when required details remain ambiguous. Apply the parts that are clear when they can be updated independently.
2. Check each item and apply the relevant changes:
   - Add the issue to the correct Project if needed and set the Project's Status to the option that reflects the work, such as Todo or In Progress.
   - In a multi-app project, format the issue title as `[<app name>] <brief description>` with the app name in lowercase. Apply the app code as a lowercase GitHub label. For example, use `[weather] Fix forecast refresh` and the label `wth`. Resolve the established app name and code from the project or repository and ask for either if it is missing or ambiguous. Keep a matching prefix only once and normalize its casing. Reuse the lowercase label if it exists. If GitHub already has a differently cased label, ask before renaming it because that affects the entire repository. Otherwise, create the lowercase label when authorized to manage repository labels.
   - Update applicable labels while retaining existing labels that still apply. Set the appropriate issue type from the available types.
   - Link the implementing PRs or branches in Development when supported and consistent with the intended closure behavior. Otherwise, record their URLs on the issue.
   - Record applicable parent/sub-issue and blocking relationships using GitHub's native links when available. Use a plain issue reference for related work that has no hierarchy or dependency.
3. Re-read the issue and its Project item after saving. Report verified changes and any fields that could not be saved or verified.
