# Journey in Bhutan: final full check (2 Jan 2027)

Website: www.journeyinbhutan.com · App: Android (Flutter) · Database: Supabase

This covers four things: what I checked, what works, what doesn't, and what I couldn't check and why. The last section lists what you need to do.

---

## 1. New: email notifications for bookings, cancellations and chats

**Before:** people were told only by the bell inside the website or app. Emails went out for just a few website events. The app sent no emails. Group chat messages told nobody.

**Now** (built, tested, waiting for you to run one script): every notification also goes out by email, whether it happened on the website or in the app.

| Event | Who is told | Bell (web or app) | Email after SQL 21 |
|---|---|---|---|
| New booking request | Operator, plus the guide if one was requested | Yes | Yes |
| Booking confirmed / declined | Traveller | Yes | Yes |
| Booking cancelled by traveller | Operator | Yes (tested on web and app) | Yes |
| Chat message (1-to-1) | The other person | Yes | Yes, at most 1 per conversation every 30 min |
| Group chat message | Other group members | **New** (wasn't there before) | Yes, at most 1 per group every 30 min |
| Guide assigned to a trip | Guide and traveller | Yes | Yes |
| Guide asks to join a team / is accepted | Operator / guide | Yes | Yes |
| "Suggest a trip" / trip request | Admins | Yes ("New trip request") | Yes |
| New direct booking | Admins | **New** | Yes |
| Package sent for review, ID document, payment proof, feedback, contact form | Admins | Yes | Yes |

**Safety built in:**
- An email is only sent between people who are actually connected (a chat, a booking, the same team or group) or to or from an admin. Strangers can't use it to email people.
- Each notification can be emailed only once, and only within 15 minutes of being created.
- One account can cause at most 20 emails an hour.
- Links in emails always stay on journeyinbhutan.com.
- If email fails, the booking or message is still saved.

**How I tested it:**
- The database script ran twice on a test copy of the database. All 21 cases passed:
  - the right people emailed
  - strangers blocked
  - duplicates blocked
  - old notifications skipped
  - the hourly cap works
  - saving still works when email is down
  - visitors and signed-in users can't call the email function directly
  - group chat: the welcome message is skipped, as are non-members and forged senders
- The new website route `/api/notification-email` is live. It rejects bad requests correctly. Until you run SQL 21 it answers "could not check", which is expected.

**Phone push notifications and SMS / WhatsApp messages are not possible yet.** They need outside services:
- Firebase for push
- an SMS / WhatsApp provider such as Twilio, which costs money per message

You'd have to create those accounts. Once you do, I can connect them.

---

## 2. "Suggest a trip" test

I couldn't send you a real one:
- It needs a signed-in traveller account. I don't have a working password for the test account.
- New accounts need email confirmation.
- My sandbox blocks the Cloudflare captcha.

What I did:
- **On the live site:** opened Explore, then **Plan My Trip**, filled in the country and budget, and pressed **Send Request**. It correctly sent me to sign in first, and nothing was saved.
- **On a local copy of the site with simulated accounts:** the same form as a signed-in traveller saved the request. Admins get the "New trip request" notification from the database.

**To test it yourself**, see section 6, steps 1 to 4.

---

## 3. What I checked, and the results

### Website pages (live site)
- 23 public pages opened on a computer screen and an iPhone-size screen: 46 page loads.
  - 42 loaded fine.
  - 4 were deliberate "not found" tests, which correctly show the 404 page.
- 252 buttons clicked. None caused an error.
- 15 internal links checked. All work.
- No page scrolls sideways on phone. No page errors.

### Text (every word on 20 public pages)
- Spell-checked all of it. I fixed 4 words so the site is consistently British English (merged and live):
  - honor → honour
  - organized → organised
  - Artifacts → Artefacts
  - tshechus → tsechus
- Every other flagged word is correct: Bhutanese place names, SDF, Drukair and similar.
- No stray code words on any page ("undefined", "null", "lorem ipsum" and so on).
- Every page has a browser title, a search-engine description and one main heading. The Login and Reset-password pages were missing a main heading; fixed and live.

### Images
- Every image on every page loads, including background images.
- Every image has a description for screen readers and Google.
- One home-page image (winter season) was flagged at first. It loads fine when you scroll to it; the flag came from my fast-scrolling test.

### Security (144 checks as a visitor or attacker)
**Passed:**
- Private tables can't be read or changed by visitors.
- Private ID documents can't be downloaded.
- Admin and owner-only database functions are refused.
- Emails and phone numbers of users are not exposed.
- Secret files (.env, .git, config) all return "not found".
- No secret keys in the website's code.
- All security headers are present.
- Forms refuse requests from other websites.
- Script-injection attempts are not reflected back.
- http:// redirects to https://.

**Open, by design:** the "itinerary-documents" folder is publicly downloadable. Operators' trip PDFs are meant to be shared, but 2 old trial PDFs are still in it.

**Open, older finding:** a signed-in user can put a fake bell notification into another user's bell (up to 60 an hour).
- The new email system blocks this from reaching anyone's inbox.
- The bell itself is still open. I can close it, but it touches every place that creates notifications, so I haven't changed it without your go-ahead.

### Website flows (local copy with simulated accounts, computer and phone)
- **Traveller** (all passed):
  - open a trip and all its tabs
  - save a trip
  - request a curated trip
  - book an operator package (an empty form is refused)
  - ask the operator a question
  - cancel a booking (asks "are you sure", then tells the operator)
  - Plan My Trip
- **Operator** (all passed):
  - create a package with days
  - validation on the package form
  - submit for review
  - confirm a booking (traveller told)
  - assign a guide
  - messages
- **Guide** (all passed): bookings, messages.

### App
- Automatic tests: 16 of 16 pass.
- Code check: 0 errors, 0 warnings (65 minor style tips).
- The Android build succeeds on GitHub.
- Every tab and profile item tapped for traveller, operator and guide: 0 errors.
- Booking request, cancel booking ("Keep it / Cancel request" and the operator is told), chat, feedback, guide calendar and operator "Copy code" all work.

---

## 4. Not working / needs a decision

| # | Item | What to do |
|---|---|---|
| 1 | Emails from section 1 are not on yet | Run RUN_THIS_21 (section 6) |
| 2 | 2 old trial PDFs are publicly downloadable | Delete them in Supabase → Storage → itinerary-documents |
| 3 | Fake bell notifications possible between signed-in users | Tell me if you want it closed |
| 4 | The "Verify your identity to book" label, but unverified travellers can still send booking requests (web and app) | Decide: block unverified bookings, or change the wording |
| 5 | No WhatsApp support number set, so "Contact us" falls back to email | Set it in the admin settings |
| 6 | No phone push, SMS or WhatsApp notifications | Needs Firebase / an SMS provider account (section 1) |
| 7 | The Reset-password page's browser tab shows the general site title | Cosmetic; I can fix it if you like |

---

## 5. Not checked, and why

| Item | Why |
|---|---|
| Sending a real Suggest a trip, booking or chat on the live site | No working test-account password; new accounts need email confirmation; captcha blocked in my sandbox |
| Whether emails actually arrive in an inbox | I can't see any inbox, and I can't see whether the email key (RESEND_API_KEY) is set in Vercel |
| Admin pages while signed in | No admin login |
| The app on a real Android phone | I test the app's web version in a browser. The APK builds fine, but I can't install it on a phone |
| Google sign-in, Cloudflare captcha, exchange rates, WhatsApp links, Wikimedia photo-credit links | My sandbox blocks those sites (they work for normal visitors) |
| Live messages between two real devices at once | Needs two real accounts |

---

## 6. For you to check (in this order)

1. **Run the database script.** Open Supabase → SQL Editor and paste the whole of `supabase/migrations/RUN_THIS_21_email_notifications.sql` (Chojay repo, branch `claude/sweet-wozniak-n0apwp`). Press Run. You should see 4 rows at the bottom: 3 triggers and pg_net.
2. **Check the email key.** In Vercel → the project → Settings → Environment Variables, make sure **RESEND_API_KEY** exists. In Resend, make sure journeyinbhutan.com is verified.
3. **Tell me once step 1 is done.** I'll then merge website PR #129. It stops the website's old booking, suggestion and package emails, so nobody gets two. You can also merge it yourself.
4. **Suggest a trip test.** Sign in with a traveller account (not your admin account) → Explore → **Plan My Trip** → fill in the country and budget → **Send Request**.
   - **Bell:** your admin bell (website admin page or app) should show "New trip request". This works even today.
   - **Email:** your admin email should get "New trip request — Journey in Bhutan" within a minute, once steps 1 and 2 are done.
5. **Chat test.** From a second account, send your account a chat message. An email should arrive within a minute. A second message within 30 minutes won't send another email.
6. **Phone test.** Install the latest APK from the GitHub "beta" release, sign in, and tap through.
7. **Tidy up:**
   - delete the 2 trial PDFs (section 4, item 2)
   - set the WhatsApp number
   - decide on the verification wording
8. **Optional:** send me the test-account password in a safe way, so I can repeat the real-account flows end to end.

---

## What changed today

| Where | Change | Status |
|---|---|---|
| Website PR #127 | Edit public profile: operators only; no false "Saved" | Merged, live |
| Website PR #128 | New email route for notifications | Merged, live (inactive until SQL 21) |
| Website PR #130 | British spelling; main headings on the sign-in pages | Merged, live |
| Website PR #129 | Remove the website's duplicate emails | **Open: merge after SQL 21** |
| App fc1ced5 | A late background error no longer replaces the whole app | Pushed, APK built |
| App 26204e2 | RUN_THIS_21 (emails, group-chat notifications, admin booking alert) | Pushed: **you run it** |

---

## Update (later on 2 Jan 2027): privacy lock and phone notifications

| Item | Status |
|---|---|
| RUN_THIS_21 (emails) | **Run by you.** The live site answers correctly |
| RUN_THIS_22 (nobody sees anyone else's notifications) | **Run by you.** Check result: 0 other people's notifications visible, 7 own |
| Website PR #129 (no duplicate emails) | Merged |
| Website PR #131 (admin bell ignores alerts for others) | Merged |
| Phone pop-up notifications (Android): app + RUN_THIS_23 + website PR #132 | Built, tested, merged. RUN_THIS_23 run by you, and the live site sees it |
| App ID changed to `com.journeyinbhutan.app` | Done. New APK on the GitHub "beta" release. Uninstall the old app first |
| FIREBASE_SERVICE_ACCOUNT in Vercel | Added by you (redeploy once) |

**Still to check on a real phone** (I can't reach Google from my sandbox):
1. Install the new APK and sign in with Google. This confirms the new Supabase redirect works.
2. Allow notifications, close the app, and have another account message you. A pop-up should appear within seconds.

**Not included yet:** iPhone (needs an Apple developer account) and website browser pop-ups.

### Website pop-up notifications (website PR #133), live
- Signed-in people see a card on their dashboard (admins on the admin overview): **"Get a pop-up for new bookings and messages"**, with **Turn on** and **Not now**.
- After they allow it, every notification pops up on that device even with the website closed. Tapping it opens Messages or Bookings. Signing out removes the browser.
- **Works on:** Android phones (Chrome) and computers (Chrome, Edge, Firefox). iPhones only for sites added to the home screen, so email stays the way for iPhone users.
- **Still to check on a real browser:** my test browser has no push service, so the real Firebase subscription can't run here.

---

## Live check with the three test accounts (2 Jan 2027)

You reset the test accounts' password with SQL (only a scrambled copy was shared). I then signed in as **Test Traveller**, **Test Operator** and **Test Guide** on the live website and in the current app build, and used only those three accounts. Bhutan Visit was never touched.

### Emails: working end to end
- The trip suggestion sent at 13:22 UTC reached your admin inbox. That confirms the whole path: database, then website, then Resend, then inbox. `RESEND_API_KEY` is set.
- Every step below also sent its email to the test Gmail inboxes, which are yours.

### Website: every tab, computer and phone sizes
| Role | Tabs checked | Problems |
|---|---|---|
| Traveller | Your Trip, Saved, My Bookings, Messages, Help, bell, festival calendar, profile | None. Saved takes about 3 seconds to load. |
| Operator | Dashboard (Overview, My Guides), My Packages, Bookings, Messages, bell, calendar, profile, Edit public profile | None |
| Guide | Overview, Calendar, Bookings, Messages, bell, calendar, profile | None |
| All roles | Explore, Festivals, How booking works, Operators while signed in | None |

Across 46 extra checks and every tab, there were no page errors, no failed requests, no broken text and no sideways scrolling.

### Real actions between the test accounts
| Step | Done on | Right person notified | Email sent | Reached anyone else |
|---|---|---|---|---|
| Traveller messages operator | website chat | yes | yes | no |
| Operator replies | website chat | yes | yes | no |
| Guide messages operator | website chat | yes | yes | no |
| Traveller sends booking request | same save the operator page does | yes | yes | no |
| Operator confirms it | website Bookings tab | yes | yes | no |
| Traveller cancels a waiting request | website My Bookings | yes | yes | no |
| Operator declines a request | website Bookings tab | yes | yes | no |
| Operator creates a group and writes in it | website Groups | traveller and guide, not the sender | yes | no |
| Traveller messages operator | **app** | yes | no, as designed (at most one chat email per conversation every 30 minutes) | no |

**Privacy:** each account tried to read the other two accounts' notifications, and all 6 attempts returned nothing.

### App, current code, live database
- **Traveller:** Explore, Saved, My trips, Chat and Profile all load. The booking and messages made on the website appear in the app.
- **Operator:** Packages, Bookings, Guides (team and join code), Chat and Profile all load.
- **Guide:** Home, Calendar, Bookings, Chat and Profile all load.
- The only message was "Couldn't load today's rate". That's because my sandbox blocks the exchange-rate service, not an app problem.

### Fixed
- **Website PR #134 (live):** the group chat create button said "CREATE GROUP WITH 1 MEMBERS" before anyone was added. It now says "CREATE GROUP", then "CREATE GROUP WITH N PEOPLE". The group name box now has a label for screen readers.

### Found, with SQL ready: `RUN_THIS_24_booking_rules_and_test_cleanup.sql`
- The website and app only let a traveller cancel while a request is waiting. But the database let a traveller cancel a **confirmed** booking by going around the website, without telling the operator.
- The database also let a traveller change the price, dates or number of travellers on their own booking, which no screen offers.
- After RUN_THIS_24, a traveller can only edit their travel details and cancel a waiting request. Operators aren't affected.
- The script also removes the test group chat, and tests itself before keeping any change. I tested it locally, including running it twice.

### Test data left behind
All of it is on the test accounts and marked "LIVE TEST" or "TEST ONLY":
- test messages
- 3 test bookings, now all cancelled or declined
- their notifications
- one trip request, "TEST ONLY", which you can delete in Admin → Itineraries

### Still for you to check
- **Phone pop-ups:** the test accounts have no phone registered. Install the new APK, sign in, allow notifications and send yourself a message.
- **Website pop-ups:** turn them on in normal Chrome and send yourself a message. My sandbox browser can't receive push.

## Full re-test (2 Jan 2027, afternoon)

I tested the site and app again as a visitor, a traveller, an operator, a guide and an attacker. I used only the three test accounts. Nothing was written to or sent to Bhutan Visit or any real user.

### Broken or needs you

| # | What | Where | What to do |
|---|---|---|---|
| 1 | **Festival dates are all 2026.** It is now 2027, so the festival page and the app calendar show last year's dates. The website says so; the app calendar doesn't explain it. | Website `/festivals`, app Calendar, `events` table | Send me the official 2027 dates (they move with the lunar calendar, so I won't guess them), or add them in Admin. |
| 2 | **A traveller can still change or cancel a booking the operator already answered**, by calling the database directly. The website and app don't offer this; the database still allows it. Checked again today: direct cancel and price change on a confirmed test booking both went through. | Database | Run `RUN_THIS_24_booking_rules_and_test_cleanup.sql` (updated: it now removes both test group chats). It should end with `booking rule updated` and `0`. |

### Fixed today

- The reset-password page had the general site title in the browser tab. It now says "Reset your password | Journey in Bhutan" (website #135, live).
- The feedback form offered "Payment issue", but there are no payments. Removed it from the website (live) and from the app (next app build).
- The group-chat button now says "CREATE GROUP WITH N PEOPLE" (website #134, live).

### Working

**Public website (computer and phone)**
- All 22 pages open, and unknown pages return a proper 404.
- All 15 sitemap links work.
- Every page has one main heading, a title and a description.
- Every image has a description.
- No spelling mistakes: the only unusual words are Bhutanese names and brands.
- Nothing runs off the edge on a phone.

**Festivals page**
- The dzongkhag filter works for 20 dzongkhags.
- The month list and calendar open.
- It shows a note that upcoming dates aren't announced yet.

**Signed in, all tabs for traveller, operator and guide, on computer and phone**
- Every tab opens with no errors and no failed requests.
- The Saved tab and the guide's calendar take 2 to 3 seconds to load.

**Live actions**
- Each of these sent the right person a bell notification and an email, and nobody else:
  - traveller→operator chat
  - operator→traveller chat
  - guide→operator chat
  - a booking request
  - operator confirms
  - operator declines
  - traveller cancels a waiting request
  - a group chat
- The person who sends never gets their own notification.

**Feedback**
- Sent as the traveller. It saved, and the form shows "Thank you!".
- An email should be in the admin inbox with the subject "New feedback" and the text "TEST ONLY".

**App (Android build, run in a browser)**
- All tabs open for all three roles.
- Operator Confirm works, and the traveller got a notification and an email.
- Traveller "Cancel request" asks "Keep it / Cancel request" and works, and the operator got a notification and an email.
- The festival calendar opens. Only exchange rates didn't load, because my test computer can't reach that site; it works on a real phone.

**Attacker checks (50)**

*Pass*
- A traveller can't see anyone else's messages, bookings, notifications, groups, feedback or phone registrations.
- They can't read another person's email, phone or ID documents.
- They can't make themselves admin.
- They can't approve themselves.
- They can't book in someone else's name, or create an already-confirmed booking.
- They can't edit another person's profile.
- They can't run admin or server functions.
- They can't list or upload private files.
- The admin page sends visitors to sign-in and travellers back to their dashboard.
- Security headers are all set. http goes to https.
- No hidden files are exposed (.env and .git return 404).

*Known, no change*
- Someone in a group chat can send another member a bell notification with their own wording, and it emails them. It always shows who really sent it, and it only works between people who already share a chat, booking or team. Fine for now.
- Files in the itinerary-documents storage can be opened by anyone who already has the exact link. Nobody can list them.

### Test data left from today (test accounts only)
- Test bookings: all are declined or cancelled.
- Test messages.
- Notifications named "LIVE TEST", "APP TEST" and "SECURITY TEST".
- One "TEST ONLY" feedback.
- Two test group chats (RUN_THIS_24 removes them).

Nothing belongs to a real user.
