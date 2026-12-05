# Expenza v1.2.3

**Version:** `1.2.3` (build 10)

Sharing bills into Expenza is quicker and works every time, PDFs are handled safely, and the Add Expense screen has a cleaner, modern design.

## What's new

- **New share sheet.** Sharing a photo or PDF to Expenza opens a simple panel with three choices: **AI-Scan Receipt**, **Add to Existing Expense** or **Manual Entry**. *Add to Existing Expense* attaches the bill to an expense you already recorded.
- **Add Expense panel.** A trip's **Add Expense** button opens the same panel with **AI-Scan Receipt** and **Manual Entry**.
- **PDF pages become images.** Every page of a PDF (shared, uploaded or scanned with AI) is added as a picture of the bill.
- **PDF page limit.** PDFs with more pages than your limit (5 by default) ask first: **Cancel upload** or **Continue anyway**, so a large file picked by mistake can't slow down the app. Pages are converted one by one with a progress bar and Cancel. Change the limit in **Profile → PDF Attachments**.
- **Redesigned Add Expense screen:**
  - A large **₹ Amount** at the top, shown in Indian format (₹1,23,456.50)
  - **Category chips** with icons instead of dropdowns
  - Android's standard **date picker**, with a date range for multi-day expenses and **Check-in → Check-out** (with number of nights) for accommodation
  - A **Pax** stepper with big − / + buttons
  - **Scan · Gallery · PDF** buttons for bills, and larger bill thumbnails with page numbers
  - A single **Save** button; leaving with unsaved changes asks **"Discard changes?"**

## Fixes

- **Sharing works on the first try**, even when Android had put Expenza to sleep. Previously the first share could be silently lost.
- **PDF report summary is never cut off.** With many categories, the summary table, Grand Total and charts continue on the next page.
- The amount field no longer accepts values like "1.2.3", which could make saving fail.
- The Save button is never hidden behind the phone's navigation bar.
- Better support for TalkBack and large text on the Add Expense screen.

## Installing

- **If you have v1.2.2:** install over it, or update from inside the app. Your trips, expenses and bills are kept.
- **If you have v1.2.0 or v1.2.1:** see the v1.2.2 release notes. Those versions need a one-time reinstall.

### Which file to download
- **app-arm64-v8a-release.apk**: most phones from the last few years (recommended)
- **app-armeabi-v7a-release.apk**: older 32-bit phones
- **app-x86_64-release.apk**: emulators and x86 devices

Requires Android 7.0 or later.
