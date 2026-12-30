---
title: Importing members
parent: Getting started
nav_order: 5
---

# Importing members

Edify gets your ward's members from the member list in Leader and Clerk Resources (LCR). You copy the list from LCR and
paste it into Edify, and Edify picks out the names, genders, birthdates, households and contact details. Members of the
bishopric and clerks can import.

Use a computer if you can: copying the whole list is hard on a phone. Importing takes just a minute or two.

## Copying the list from LCR

1. In another browser tab, sign in to [LCR](https://lcr.churchofjesuschrist.org) and open the
   [member list](https://lcr.churchofjesuschrist.org/records/member-list).
2. Open the **Individuals** tab.
3. **Scroll to the very bottom of the list.** LCR loads members a page at a time, so the list is incomplete until you
   reach the end.
4. Click a blank part of the page (not a name, phone number or email), then select everything (Command-A on a Mac,
   Control-A on Windows) and copy it (Command-C or Control-C).

You don't need to trim anything. Edify ignores LCR's menus and headings.

## Pasting it into Edify

1. In Edify, choose **Imports**, then **Import Members**.
2. Under **Which tab did you copy?**, choose **Individuals**.
3. Click in the **Individuals tab** box and paste (Command-V or Control-V).
4. Scroll to the end of what you pasted and check for a line like "Count: 412". If it's missing, the list didn't copy
   in full: go back to LCR, scroll to the bottom again and copy it again.
5. Choose **Import**.

{% include screenshot.html src="getting-started/import-form.webp" alt="The import form with Individuals chosen, the start and end of the Individuals tab pasted in, ending with Count: 35, and an Import button." %}

The import runs in the background. The **Imports** page shows its progress and, when it's done, how many rows were
imported. See [Checking an import](../checking-an-import/) for what the numbers mean and what to do if it fails.

Edify deletes the text you pasted once the import ends. It keeps each member's birth year, not the full birthdate.

### Households

The **Households** tab adds who lives with whom, and family phone numbers and emails. To import it, copy that tab the
same way and choose **Households**, or choose **Individuals + Households** to paste both tabs at once.

Import **Individuals** first. The Households tab has no genders or birthdates, so it can't add anyone Edify hasn't seen
on the Individuals tab.

## Keeping members up to date

Import again whenever the ward changes, such as every month or after move-ins. Each import updates the members Edify
already has, so nothing is duplicated, and:

- adds anyone new, and
- marks anyone missing from the latest list as **Moved**. Moved members keep their speaking history, and the members
  page can hide them.

If Edify finds two records that may be the same person, such as one added by hand and one from LCR, the **Members** page
shows a notice. Choose **Review** to merge or dismiss each pair.
