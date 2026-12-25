---
title: Checking an import
parent: Getting started
nav_order: 6
---

# Checking an import

After you [import members](../importing-members/), the **Imports** page shows how it went. Members of the bishopric and
clerks can see it: choose **Imports** at the top of the page. The newest import is first, and the list updates by
itself while an import runs.

Each row shows:

- **Created:** when the import was started, and **By:** who started it
- **Directory:** which LCR tab it came from, Individuals or Households
- **Rows:** how many members or households Edify read from what you pasted
- **Good/Bad/Ignored:** how many were saved, how many couldn't be saved, and how many were skipped on purpose
- **Status:** **Waiting** and the steps in between while it runs, then **Finished** or **Failed**

{% include screenshot.html src="getting-started/imports.webp" alt="The Imports page: four imports, newest first, each with its number, when it was started and by whom, its tab, rows, good, bad and ignored counts, time taken and status. The newest shows Failed, with 29 good, 2 bad and 4 ignored." %}

## Good, bad and ignored

**Good** rows were saved: new members were added and existing ones updated.

**Ignored** rows are members younger than 8, who are too young to be asked to speak. Edify leaves them out on
purpose, so these numbers are normal.

**Bad** rows couldn't be saved. Choose the import's number to open it. The page says what was saved, and under
**Problems** lists each row that couldn't be saved, with the member's name, what went wrong and what to do.
**Every row of this import**, at the bottom, opens the full list of rows, each marked Saved, Ignored or Failed.

{% include screenshot.html src="getting-started/import-problems.webp" alt="An import that failed: it saved 29 of 35 members, explains that the Moved and New badges weren't updated, and under Problems lists two rows, one missing a gender and one missing a birth date, each with what to do." %}

## When an import fails

An import shows **Failed** when anything went wrong, even if most rows were saved. Two kinds of failure are common.

**Nothing was saved.** The page says what was wrong with the paste:

| The page says | What to do |
|:--|:--|
| LCR's list was filtered or hadn't finished loading | Clear any search or filter in LCR, scroll to the very bottom, and copy it again. |
| Part of the list is missing | The top of the list or the "Count:" line at the bottom didn't copy. Copy the whole page again. |
| The paste is missing one of LCR's columns | Edify needs Name, Gender, Birth Date, Phone Number and E-mail. Copy the **Individuals** tab with those columns showing. |
| The paste is from another tab | You chose **Households** but pasted another tab. Check which tab you copied. |

**A few rows failed.** The rest were saved, and **Problems** names each member that wasn't:

- **"Gender can't be blank"** or **"Birth year can't be blank":** LCR's list didn't include that member's gender or
  birth date, so Edify can't add the member. You can
  [add the member by hand](../../members/members-list/#adding-a-member-by-hand).

## What a failed import leaves out

Even when most rows are saved, a failed **Individuals** import doesn't update who shows as
[Moved](../../members/members-list/#badges) or New. Those badges change only after an import finishes. Once you've
fixed what you can, import again: rows that are already saved are simply updated.

If an Individuals and Households import run together and the Individuals import saves no one, the Households import
doesn't run, and says so. Fix the Individuals paste and import both tabs again.

If you can't tell why an import failed, write to [support@edifyapp.org](mailto:support@edifyapp.org) with the import's
number. Please don't paste member details into the email.
