"""Writes the XML language dictionaries used by the mobile app and checks them.

    python tools/build_dictionaries.py          # write mobile/assets/i18n/*.xml
    python tools/build_dictionaries.py --check  # verify every key used in lib/ exists
    python tools/build_dictionaries.py --export nyn   # spreadsheet for a translator to fill in

A filled-in spreadsheet at tools/translations/<code>.csv overrides the text in this file,
so translators never need to edit Python.

English is the source of truth. Other languages may be partial: the app falls
back to English for any key a translation does not have.
"""
import csv
import pathlib
import re
import sys
from xml.sax.saxutils import escape

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "mobile" / "assets" / "i18n"
SHEETS = ROOT / "tools" / "translations"

EN = {
    # general
    "back": "Back", "cancel": "Cancel", "sponsored": "Sponsored", "sponsored_open": "Open",
    "error_offline": "No internet right now. Your work is safe on this phone.",
    "error_generic": "Something went wrong. Please try again.",
    "contact_error": "Enter a phone number like 0772 123456, or an e-mail address.",
    # splash and welcome
    "splash_tagline": "Protect River Rwizi with one photo.",
    "welcome_title": "Choose your language",
    "welcome_body": "You can change it later in Settings.",
    "welcome_continue": "Continue",
    # navigation
    "nav_home": "Home", "nav_reports": "Reports", "nav_wallet": "Points", "nav_inbox": "News", "nav_cases": "Cases",
    # home
    "home_hello": "Hello", "home_hello_name": "Hello, {name}",
    "home_help": "Ask the guide", "home_settings": "Settings",
    "home_question": "See harm to the river?",
    "home_question_sub": "Building, dumping, digging or grazing near the water.",
    "home_report": "Report", "home_report_semantic": "Report a problem. Opens the camera.",
    "home_private": "You do not need to give your name.",
    "home_my_reports": "My reports", "home_no_reports": "None yet",
    "home_points": "Points", "home_points_join": "Join to earn rewards", "home_points_spend": "Swap for rewards",
    # sync
    "sync_ok": "Everything is sent.",
    "sync_running": "Sending and checking for updates.",
    "sync_offline": "No internet. You can still report.",
    "sync_offline_waiting": "No internet. {n} saved, will send later.",
    "sync_waiting_n": "{n} waiting to send.",
    "sync_waiting": "Saved on this phone", "sync_sending": "Sending", "sync_failed": "Could not send",
    # report flow
    "report_opening_camera": "Opening the camera",
    "report_camera_error": "The camera could not open. Check that EcoGuard is allowed to use it.",
    "report_step_details": "Add details", "report_step_send": "Send",
    "report_step_of": "Step {n} of {total}",
    "report_photo_semantic": "The photo for this report",
    "report_retake": "Take again",
    "report_location_ok": "Location attached",
    "report_location_finding": "Finding where you are. Stay in the open if you can.",
    "report_location_off": "Location is switched off. Officers need it to find the place.",
    "report_location_denied": "EcoGuard is not allowed to use location. Officers need it to find the place.",
    "report_location_unavailable": "Could not find where you are. Move into the open and try again.",
    "report_location_open_settings": "Turn on location", "report_location_retry": "Try again",
    "report_what": "What is happening?",
    "report_what_hint": "Optional. Skip it if you are not sure.",
    "report_more": "Tell us more, if you like",
    "report_describe": "Write a few words (optional)",
    "report_next": "Next", "report_need_location": "Waiting for location", "report_send": "Send report",
    "report_save_error": "The report could not be saved. Free some space on the phone and try again.",
    "report_missing": "This report is not on this phone.",
    # categories
    "cat_construction": "Building", "cat_waste_dumping": "Dumping rubbish", "cat_cultivation": "Farming",
    "cat_sand_mining": "Digging sand", "cat_grazing": "Animals grazing", "cat_wastewater": "Dirty water",
    "cat_vegetation_clearing": "Cutting plants", "cat_other": "Something else",
    # voice
    "voice_title": "Record a voice note", "voice_hint": "Say what you see, in any language.",
    "voice_record": "Start recording", "voice_stop": "Stop recording", "voice_play": "Play the voice note",
    "voice_stop_playing": "Stop playing", "voice_delete": "Delete the voice note",
    "voice_recording": "Recording {time}", "voice_tap_stop": "Tap the square to stop.",
    "voice_ready": "Voice note {time}", "voice_attached": "Attached to your report.",
    "voice_permission": "Allow the microphone to record a voice note.",
    "voice_error": "Recording did not start. You can type instead.",
    # how to send
    "send_title": "How do you want to send it?",
    "send_body": "Officers never see who you are, whichever you choose.",
    "send_anon_title": "Without my name", "send_anon_body": "Nothing about you is sent.",
    "send_contact_title": "With my phone number", "send_contact_body": "So we can tell you what happened. No account needed.",
    "send_contact_field": "Phone number or e-mail",
    "send_account_title": "With an account", "send_account_body": "Follow your report and earn points for rewards.",
    "send_perk_track": "Follow progress", "send_perk_points": "Earn points", "send_perk_private": "Name stays hidden",
    # sent
    "sent_title": "Report sent",
    "sent_body": "Officers can see it now. Thank you for looking after the river.",
    "sent_saved_title": "Report saved",
    "sent_saved_body": "There is no internet right now. It is safe on this phone and will send itself when you are connected.",
    "sent_failed_title": "Not sent yet", "sent_retry": "Try again",
    "sent_code": "Your report code", "sent_code_copied": "Code copied.",
    "sent_in_buffer": "Inside the protected 100 metres",
    "sent_join": "Want to follow this report and earn points? Create a free account. This report will be added to it.",
    "sent_join_action": "Create account", "sent_done": "Done",
    # sign in
    "auth_signin_title": "Sign in", "auth_signin_body": "Community members and officers sign in here.",
    "auth_create_title": "Create your account", "auth_create_body": "Follow your reports and earn points. Officers still cannot see your name.",
    "auth_name": "Your name", "auth_name_error": "Enter your name.",
    "auth_identifier": "Phone number or e-mail", "auth_identifier_hint": "For example 0772 123456",
    "auth_password": "Password", "auth_password_hint": "At least 6 letters or numbers.", "auth_password_error": "Use at least 6 letters or numbers.",
    "auth_show_password": "Show password", "auth_hide_password": "Hide password",
    "auth_signin_action": "Sign in", "auth_create_action": "Create account",
    "auth_have_account": "I already have an account", "auth_need_account": "I am new here",
    "auth_claimed": "{n} earlier reports were added to your account.",
    "auth_back_to_signin": "Back to sign in",
    "verify_title": "Enter your code", "verify_sending": "Sending you a code.",
    "verify_body": "We sent a 6-digit code to {to}. It proves the number is yours, so reports you sent with it can be added to your account.",
    "verify_code": "6-digit code", "verify_code_error": "Enter all 6 digits.",
    "verify_dev_code": "Test server code: {code}",
    "verify_action": "Confirm", "verify_resend": "Send a new code", "verify_later": "Do this later",
    "verify_done": "Confirmed. Thank you.",
    "forgot_link": "Forgot password?", "forgot_title": "Reset your password",
    "forgot_body": "Enter your phone number or e-mail. We will send you a code.", "forgot_action": "Send code",
    "reset_title": "Choose a new password", "reset_body": "Enter the code we sent you and a new password.",
    "reset_new_password": "New password", "reset_action": "Save and sign in", "reset_done": "Password changed. You are signed in.",
    "settings_verify": "Confirm my number", "settings_verify_why": "Confirm your phone number or e-mail to add reports you sent with it.",
    # my reports and detail
    "reports_title": "My reports", "reports_empty_title": "No reports yet",
    "reports_empty_body": "When you report a problem it appears here, with what happens next.",
    "status_saved": "Saved on this phone", "status_submitted": "Received", "status_under_review": "Being checked",
    "status_accepted": "Accepted", "status_assigned": "Officer on the way", "status_field_verified": "Site visited",
    "status_resolved": "Resolved", "status_rejected": "Not taken forward", "status_info_requested": "Officer asked a question",
    "detail_in_buffer": "Inside protected zone", "detail_outside_buffer": "Outside protected zone",
    "detail_points": "{n} points", "detail_your_words": "What you wrote", "detail_progress": "What has happened",
    "detail_ai_title": "What the photo check saw",
    "detail_ai_body": "It looks like: {what}. Certainty: {level}.",
    "detail_ai_note": "This is a computer's first look. An officer makes the decision.",
    "confidence_high": "high", "confidence_medium": "medium", "confidence_low": "low",
    # wallet
    "wallet_title": "Points", "wallet_balance": "You have", "wallet_points": "points",
    "wallet_join_title": "Earn rewards for good reports",
    "wallet_join_body": "Create a free account to collect points when officers confirm what you report.",
    "wallet_join_action": "Create account",
    "wallet_how": "How you earn",
    "earn_report_received": "Report received", "earn_report_accepted": "Officer accepts it",
    "earn_report_verified": "Confirmed at the site", "earn_report_resolved": "Problem resolved",
    "wallet_rewards": "Rewards", "wallet_rewards_empty": "Rewards will show here when you are online.",
    "wallet_requests": "Your requests",
    "reward_get": "Get this reward", "reward_need": "{n} more points needed", "reward_out": "Finished for now",
    "redeem_confirm_title": "Use your points?", "redeem_confirm_body": "{reward} costs {n} points.",
    "redeem_confirm_action": "Use points", "redeem_done": "Request sent. You will get a code when it is approved.",
    "redeem_pending": "Waiting for approval", "redeem_approved": "Approved. Show this code to collect.", "redeem_rejected": "Not approved. Points returned.",
    # inbox
    "inbox_title": "News and updates", "inbox_empty_title": "Nothing new",
    "inbox_empty_body": "News from the river team and updates on your reports appear here.",
    "inbox_kind_news": "News", "inbox_kind_alert": "Alert", "inbox_kind_case": "Your report", "inbox_kind_update": "App update", "inbox_new": "New",
    # settings
    "settings_title": "Settings", "settings_account": "Account",
    "settings_signed_out": "You are not signed in. You can still report.",
    "settings_sign_in": "Sign in or create account", "settings_sign_out": "Sign out",
    "settings_signed_out_note": "Signed out. Your reports stay on this phone.",
    "settings_language": "Language", "settings_comfort": "Make it easier to use",
    "settings_large_text": "Larger text", "settings_large_text_hint": "Makes all words bigger.",
    "settings_contrast": "Stronger contrast", "settings_contrast_hint": "Darker text and borders, easier in sunlight.",
    "settings_motion": "Less movement", "settings_motion_hint": "Turns off animations.",
    "settings_vibrate": "Vibrate", "settings_vibrate_hint": "A short buzz when you press important buttons.",
    "settings_help": "Help", "settings_tour": "Show me around again", "settings_guide": "Ask the guide",
    # tour
    "tour_report_title": "Start here", "tour_report_body": "Tap this button and take a photo of the problem. That is all you need to do.",
    "tour_reports_title": "Follow your reports", "tour_reports_body": "See each report you sent and what officers did about it.",
    "tour_wallet_title": "Earn rewards", "tour_wallet_body": "Collect points for reports that officers confirm, then swap them for vouchers or solar lamps.",
    "tour_help_title": "Need help?", "tour_help_body": "Ask the guide anything about using EcoGuard. It works without internet.",
    "tour_next": "Next", "tour_skip": "Skip", "tour_done": "Got it",
    # guide (keywords are comma separated; add local words people really use)
    "bot_title": "Guide", "bot_hello": "Hello. I can explain how EcoGuard works. Pick a question or type your own.",
    "bot_input": "Type a question", "bot_send": "Send question",
    "bot_go_report": "Report now", "bot_go_settings": "Open settings",
    "bot_a_fallback": "I am not sure about that one. Try one of these, or ask in other words.",
    "bot_q_report": "How do I report?", "bot_kw_report": "report, how do i report, send a report, photo, picture, camera, start, submit, take a photo",
    "bot_a_report": "Tap the big Report button on the home screen. The camera opens. Take a photo of the problem and tap Send. You can add a voice note or a few words, but you do not have to.",
    "bot_q_anonymous": "Will anyone know it was me?", "bot_kw_anonymous": "anonymous, name, know it was me, anyone know, know me, identity, secret, safe, who i am, hidden, afraid, fear, private",
    "bot_a_anonymous": "No. You can send a report without your name. Even with an account, officers only see the photo, the place and the time. They never see who sent it.",
    "bot_q_offline": "What if I have no internet?", "bot_kw_offline": "internet, offline, data, network, no connection, bundle, mb, signal",
    "bot_a_offline": "You can still report. The report is saved on your phone and sends itself when you are connected again. Photos are made small so they use little data.",
    "bot_q_location": "Why do you need my location?", "bot_kw_location": "location, gps, where, place, coordinates, map, position",
    "bot_a_location": "Officers need to find the exact place, and the app checks if it is inside the protected 100 metres along the river. Your phone adds the location by itself. Just keep location switched on.",
    "bot_q_track": "What happens to my report?", "bot_kw_track": "track, follow, status, progress, what happened, code, my report, update",
    "bot_a_track": "Open Reports to see each one and its progress. Every report has a code that starts with RWZ. If you sign in, you also get a message when an officer acts on it.",
    "bot_q_points": "How do I earn rewards?", "bot_kw_points": "points, reward, earn, voucher, wallet, money, prize, gift, solar, airtime, shopping",
    "bot_a_points": "Create a free account. You earn points when your report is received, accepted, confirmed at the site and resolved. Swap points for shopping vouchers, airtime or green items like solar lamps in Points.",
    "bot_q_account": "Do I need an account?", "bot_kw_account": "account, sign up, register, login, log in, sign in, password, join",
    "bot_a_account": "No. Reporting works without one. An account lets you follow your reports on any phone and earn points. If you reported before joining, those reports are added to your account.",
    "bot_q_what": "What can I report?", "bot_kw_what": "what can, which, types, kind, building, construction, rubbish, waste, sand, grazing, cows, farming, garden, dirty water, sewage, cutting, trees",
    "bot_a_what": "Anything that harms the river or its banks: building, farming, digging sand, animals grazing, dirty water flowing in, dumping rubbish, or cutting plants. If you are not sure, report it. The photo check and an officer will decide.",
    "bot_q_buffer": "What is the protected zone?", "bot_kw_buffer": "buffer, zone, 100, metres, meters, protected, distance, law, allowed, near the river",
    "bot_a_buffer": "The law protects the land within 100 metres of the river's highest water level. Building and other harmful activity there is not allowed. The app measures this for you from your location.",
    "bot_q_after": "Who sees my report?", "bot_kw_after": "who sees, sees my report, officer, nema, council, authority, police, review, checks",
    "bot_a_after": "Environment officers of Mbarara City. A computer first looks at the photo and guesses what it shows. Then an officer checks it, may visit the place, and records what was done.",
    "bot_q_voice": "Can I speak instead of typing?", "bot_kw_voice": "voice, speak, talk, record, audio, cannot write, cannot read, typing",
    "bot_a_voice": "Yes. After taking the photo, tap the microphone and say what you see, in any language. Tap the square to stop.",
    "bot_q_language": "How do I change language?", "bot_kw_language": "language, change language, english, runyankore, runyankole, swahili, kiswahili, luganda, translate",
    "bot_a_language": "Open Settings and choose your language. You can also make the text bigger there.",
    "bot_q_safety": "Is it safe to take photos?", "bot_kw_safety": "danger, dangerous, threat, attack, safe to take, risk, scared",
    "bot_a_safety": "Your safety comes first. Take the photo from a distance and do not argue with anyone. If you feel unsafe, leave and report later from memory with a photo of the place.",
    # officers
    "cases_title": "Cases", "cases_mine": "Assigned to me", "cases_waiting": "Waiting for review",
    "cases_offline": "No internet. Showing the last list saved.",
    "cases_empty_title": "No cases here", "cases_empty_body": "New cases appear as soon as they are assigned.",
    "case_urgent": "Urgent", "case_directions": "Directions to the site",
    "case_distance_in": "{n} m from the bank, inside zone", "case_distance_out": "{n} m from the bank, outside zone",
    "case_reporter_words": "Reporter's words", "case_ai_title": "Photo check (advisory)", "case_ai_none": "The photo check did not run. Review the evidence yourself.",
    "case_use_portal": "Other actions for this case are in the web portal.",
    "case_file_finding": "File site finding", "case_accept": "Accept", "case_reject": "Reject",
    "case_reason": "Reason for the reporter", "case_save": "Save", "case_saved": "Saved.", "case_finding_filed": "Site finding filed.",
    "finding_confirmed": "Confirmed", "finding_not_confirmed": "Not confirmed", "finding_note": "What you found",
    "finding_add_photo": "Add a site photo", "finding_photo_added": "Photo added", "finding_submit": "Submit finding",
}

# Kiswahili. Reviewed against English for meaning; needs a native-speaker pass before release.
SW = {
    "back": "Rudi", "cancel": "Ghairi", "sponsored": "Imedhaminiwa", "sponsored_open": "Fungua",
    "error_offline": "Hakuna intaneti kwa sasa. Kazi yako iko salama kwenye simu hii.",
    "error_generic": "Hitilafu imetokea. Tafadhali jaribu tena.",
    "contact_error": "Weka namba ya simu kama 0772 123456, au barua pepe.",
    "splash_tagline": "Linda Mto Rwizi kwa picha moja.",
    "welcome_title": "Chagua lugha yako", "welcome_body": "Unaweza kuibadilisha baadaye kwenye Mipangilio.", "welcome_continue": "Endelea",
    "nav_home": "Nyumbani", "nav_reports": "Ripoti", "nav_wallet": "Pointi", "nav_inbox": "Habari", "nav_cases": "Kesi",
    "home_hello": "Habari", "home_hello_name": "Habari, {name}", "home_help": "Uliza mwongozo", "home_settings": "Mipangilio",
    "home_question": "Umeona uharibifu wa mto?", "home_question_sub": "Ujenzi, utupaji taka, uchimbaji au malisho karibu na maji.",
    "home_report": "Ripoti", "home_report_semantic": "Ripoti tatizo. Inafungua kamera.",
    "home_private": "Huhitaji kutaja jina lako.",
    "home_my_reports": "Ripoti zangu", "home_no_reports": "Bado hakuna",
    "home_points": "Pointi", "home_points_join": "Jiunge upate zawadi", "home_points_spend": "Badilisha kwa zawadi",
    "sync_ok": "Kila kitu kimetumwa.", "sync_running": "Inatuma na kuangalia taarifa mpya.",
    "sync_offline": "Hakuna intaneti. Bado unaweza kuripoti.",
    "sync_offline_waiting": "Hakuna intaneti. {n} zimehifadhiwa, zitatumwa baadaye.",
    "sync_waiting_n": "{n} zinasubiri kutumwa.", "sync_waiting": "Imehifadhiwa kwenye simu", "sync_sending": "Inatuma", "sync_failed": "Haikutumwa",
    "report_opening_camera": "Inafungua kamera", "report_step_details": "Ongeza maelezo", "report_step_send": "Tuma",
    "report_step_of": "Hatua {n} kati ya {total}", "report_retake": "Piga tena",
    "report_location_ok": "Mahali pameambatishwa",
    "report_location_finding": "Inatafuta ulipo. Kaa mahali pa wazi ukiweza.",
    "report_location_off": "Huduma ya mahali imezimwa. Maafisa wanaihitaji ili kufika eneo.",
    "report_location_denied": "EcoGuard haijaruhusiwa kutumia mahali. Maafisa wanaihitaji ili kufika eneo.",
    "report_location_unavailable": "Imeshindwa kupata ulipo. Nenda mahali pa wazi kisha jaribu tena.",
    "report_location_open_settings": "Washa mahali", "report_location_retry": "Jaribu tena",
    "report_what": "Nini kinaendelea?", "report_what_hint": "Si lazima. Ruka kama huna uhakika.",
    "report_more": "Tueleze zaidi, ukipenda", "report_describe": "Andika maneno machache (si lazima)",
    "report_next": "Endelea", "report_need_location": "Inasubiri mahali", "report_send": "Tuma ripoti",
    "cat_construction": "Ujenzi", "cat_waste_dumping": "Kutupa taka", "cat_cultivation": "Kilimo", "cat_sand_mining": "Kuchimba mchanga",
    "cat_grazing": "Mifugo kuchunga", "cat_wastewater": "Maji machafu", "cat_vegetation_clearing": "Kukata mimea", "cat_other": "Kingine",
    "voice_title": "Rekodi ujumbe wa sauti", "voice_hint": "Sema unachokiona, kwa lugha yoyote.",
    "voice_recording": "Inarekodi {time}", "voice_tap_stop": "Gusa mraba kusimamisha.", "voice_ready": "Ujumbe wa sauti {time}", "voice_attached": "Umeambatishwa kwenye ripoti yako.",
    "send_title": "Ungependa kuituma vipi?", "send_body": "Maafisa hawaoni wewe ni nani, chaguo lolote utakalochagua.",
    "send_anon_title": "Bila jina langu", "send_anon_body": "Hakuna taarifa zako zinazotumwa.",
    "send_contact_title": "Na namba yangu ya simu", "send_contact_body": "Ili tukujulishe kilichotokea. Akaunti haihitajiki.",
    "send_contact_field": "Namba ya simu au barua pepe",
    "send_account_title": "Na akaunti", "send_account_body": "Fuatilia ripoti yako na upate pointi za zawadi.",
    "send_perk_track": "Fuatilia maendeleo", "send_perk_points": "Pata pointi", "send_perk_private": "Jina linafichwa",
    "sent_title": "Ripoti imetumwa", "sent_body": "Maafisa wanaweza kuiona sasa. Asante kwa kuutunza mto.",
    "sent_saved_title": "Ripoti imehifadhiwa",
    "sent_saved_body": "Hakuna intaneti kwa sasa. Iko salama kwenye simu hii na itajituma ukipata mtandao.",
    "sent_failed_title": "Bado haijatumwa", "sent_retry": "Jaribu tena", "sent_code": "Namba ya ripoti yako", "sent_code_copied": "Namba imenakiliwa.",
    "sent_in_buffer": "Ndani ya mita 100 zinazolindwa",
    "sent_join": "Unataka kufuatilia ripoti hii na kupata pointi? Fungua akaunti bila malipo. Ripoti hii itaongezwa humo.",
    "sent_join_action": "Fungua akaunti", "sent_done": "Maliza",
    "auth_signin_title": "Ingia", "auth_create_title": "Fungua akaunti yako", "auth_name": "Jina lako",
    "auth_identifier": "Namba ya simu au barua pepe", "auth_password": "Nenosiri",
    "auth_signin_action": "Ingia", "auth_create_action": "Fungua akaunti", "auth_have_account": "Tayari nina akaunti", "auth_need_account": "Mimi ni mgeni hapa",
    "reports_title": "Ripoti zangu", "reports_empty_title": "Bado hakuna ripoti",
    "status_saved": "Imehifadhiwa kwenye simu", "status_submitted": "Imepokelewa", "status_under_review": "Inakaguliwa", "status_accepted": "Imekubaliwa",
    "status_assigned": "Afisa yuko njiani", "status_field_verified": "Eneo limetembelewa", "status_resolved": "Imetatuliwa", "status_rejected": "Haikuendelezwa",
    "detail_progress": "Kilichotokea", "wallet_title": "Pointi", "wallet_balance": "Una", "wallet_points": "pointi",
    "wallet_how": "Jinsi ya kupata", "wallet_rewards": "Zawadi", "reward_get": "Chukua zawadi hii", "reward_need": "Unahitaji pointi {n} zaidi",
    "inbox_title": "Habari na taarifa", "inbox_empty_title": "Hakuna jipya", "inbox_new": "Mpya",
    "settings_title": "Mipangilio", "settings_account": "Akaunti", "settings_language": "Lugha", "settings_comfort": "Rahisisha matumizi",
    "settings_large_text": "Maandishi makubwa", "settings_contrast": "Rangi kali zaidi", "settings_motion": "Mwendo mdogo", "settings_vibrate": "Mtetemo",
    "settings_sign_in": "Ingia au fungua akaunti", "settings_sign_out": "Toka", "settings_help": "Msaada", "settings_tour": "Nionyeshe tena", "settings_guide": "Uliza mwongozo",
    "tour_report_title": "Anzia hapa", "tour_report_body": "Gusa kitufe hiki upige picha ya tatizo. Ni hayo tu.",
    "tour_reports_title": "Fuatilia ripoti zako", "tour_reports_body": "Ona kila ripoti uliyotuma na maafisa walichofanya.",
    "tour_wallet_title": "Pata zawadi", "tour_wallet_body": "Kusanya pointi kwa ripoti zinazothibitishwa, kisha zibadilishe kwa vocha au taa za sola.",
    "tour_help_title": "Unahitaji msaada?", "tour_help_body": "Uliza mwongozo chochote kuhusu EcoGuard. Unafanya kazi bila intaneti.",
    "tour_next": "Endelea", "tour_skip": "Ruka", "tour_done": "Nimeelewa",
    "bot_title": "Mwongozo", "bot_hello": "Habari. Ninaweza kueleza jinsi EcoGuard inavyofanya kazi. Chagua swali au andika lako.",
    "bot_input": "Andika swali",
    "bot_q_report": "Ninaripotije?", "bot_kw_report": "ripoti, ninaripotije, tuma, picha, kamera, anza, naripotije, jinsi",
    "bot_a_report": "Gusa kitufe kikubwa cha Ripoti kwenye skrini ya nyumbani. Kamera itafunguka. Piga picha ya tatizo kisha gusa Tuma. Unaweza kuongeza sauti au maneno machache, lakini si lazima.",
    "bot_q_anonymous": "Je, watajua ni mimi?", "bot_kw_anonymous": "jina, siri, watajua, usalama, naogopa, fiche",
    "bot_a_anonymous": "Hapana. Unaweza kutuma ripoti bila jina lako. Hata ukiwa na akaunti, maafisa wanaona picha, mahali na saa tu.",
    "bot_q_offline": "Nisipokuwa na intaneti?", "bot_kw_offline": "intaneti, mtandao, data, bando, hakuna",
    "bot_a_offline": "Bado unaweza kuripoti. Ripoti inahifadhiwa kwenye simu yako na kujituma ukipata mtandao tena.",
    "bot_q_points": "Ninapataje zawadi?", "bot_kw_points": "pointi, zawadi, vocha, pesa, sola",
    "bot_a_points": "Fungua akaunti bila malipo. Unapata pointi ripoti yako inapopokelewa, kukubaliwa, kuthibitishwa eneoni na kutatuliwa. Badilisha pointi kwa vocha, muda wa maongezi au taa za sola.",
}

# Runyankore. A first draft of the most-used strings only; everything else shows
# in English until a native speaker completes and corrects this file.
NYN = {
    "back": "Garuka", "cancel": "Rekaho",
    "splash_tagline": "Rinda Omugyera Rwizi n'ekishushani kimwe.",
    "welcome_title": "Toorana orurimi rwawe", "welcome_continue": "Gumizamu",
    "nav_home": "Oburugo", "nav_reports": "Ripoota", "nav_wallet": "Obubonero", "nav_inbox": "Amakuru",
    "home_hello": "Agandi", "home_hello_name": "Agandi, {name}",
    "home_question": "Waareeba ekirikushiisha omugyera?",
    "home_report": "Ripoota", "home_private": "Tikirikwetengwa kugamba eiziina ryawe.",
    "home_my_reports": "Ripoota zangye",
    "report_next": "Gumizamu", "report_send": "Sindika ripoota", "report_retake": "Garukamu",
    "report_what": "Niki ekiriho?",
    "cat_construction": "Okwombeka", "cat_waste_dumping": "Okunaga ebishasha", "cat_cultivation": "Okuhinga",
    "cat_sand_mining": "Okutimba omushenyi", "cat_grazing": "Okuriisa amatungo", "cat_wastewater": "Amaizi mabi",
    "cat_vegetation_clearing": "Okutema emiti", "cat_other": "Ekindi",
    "send_anon_title": "Hatariho iziina ryangye",
    "sent_title": "Ripoota yaasindikwa", "sent_saved_title": "Ripoota yaabiikwa", "sent_done": "Kyahwa",
    "settings_title": "Entebeekanisa", "settings_language": "Orurimi",
    "tour_next": "Gumizamu", "tour_skip": "Guruka", "tour_done": "Naayetegyereza",
}

# Kiswahili, second batch: completes the dictionary. Still needs a native-speaker read-through.
SW.update({
    "report_camera_error": "Kamera imeshindwa kufunguka. Hakikisha EcoGuard imeruhusiwa kuitumia.",
    "report_photo_semantic": "Picha ya ripoti hii",
    "report_save_error": "Ripoti haikuweza kuhifadhiwa. Ongeza nafasi kwenye simu kisha jaribu tena.",
    "report_missing": "Ripoti hii haipo kwenye simu hii.",
    "voice_record": "Anza kurekodi", "voice_stop": "Simamisha kurekodi", "voice_play": "Cheza ujumbe wa sauti",
    "voice_stop_playing": "Simamisha kucheza", "voice_delete": "Futa ujumbe wa sauti",
    "voice_permission": "Ruhusu maikrofoni ili kurekodi ujumbe wa sauti.",
    "voice_error": "Kurekodi hakukuanza. Unaweza kuandika badala yake.",
    "auth_signin_body": "Wanajamii na maafisa huingia hapa.",
    "auth_create_body": "Fuatilia ripoti zako na upate pointi. Maafisa bado hawawezi kuona jina lako.",
    "auth_name_error": "Weka jina lako.", "auth_identifier_hint": "Kwa mfano 0772 123456",
    "auth_password_hint": "Angalau herufi au namba 6.", "auth_password_error": "Tumia angalau herufi au namba 6.",
    "auth_show_password": "Onyesha nenosiri", "auth_hide_password": "Ficha nenosiri",
    "auth_claimed": "Ripoti {n} za awali zimeongezwa kwenye akaunti yako.",
    "auth_back_to_signin": "Rudi kwenye kuingia",
    "verify_title": "Weka namba yako ya siri", "verify_sending": "Tunakutumia namba ya siri.",
    "verify_body": "Tumetuma namba ya tarakimu 6 kwa {to}. Inathibitisha kuwa namba ni yako, ili ripoti ulizotuma nayo ziongezwe kwenye akaunti yako.",
    "verify_code": "Namba ya tarakimu 6", "verify_code_error": "Weka tarakimu zote 6.",
    "verify_dev_code": "Namba ya seva ya majaribio: {code}",
    "verify_action": "Thibitisha", "verify_resend": "Tuma namba mpya", "verify_later": "Nitafanya baadaye",
    "verify_done": "Imethibitishwa. Asante.",
    "forgot_link": "Umesahau nenosiri?", "forgot_title": "Weka nenosiri upya",
    "forgot_body": "Weka namba yako ya simu au barua pepe. Tutakutumia namba ya siri.", "forgot_action": "Tuma namba",
    "reset_title": "Chagua nenosiri jipya", "reset_body": "Weka namba tuliyokutumia na nenosiri jipya.",
    "reset_new_password": "Nenosiri jipya", "reset_action": "Hifadhi na uingie", "reset_done": "Nenosiri limebadilishwa. Umeingia.",
    "settings_verify": "Thibitisha namba yangu",
    "settings_verify_why": "Thibitisha namba yako ya simu au barua pepe ili kuongeza ripoti ulizotuma nayo.",
    "reports_empty_body": "Ukiripoti tatizo litaonekana hapa, pamoja na kinachofuata.",
    "status_info_requested": "Afisa ameuliza swali",
    "detail_in_buffer": "Ndani ya eneo linalolindwa", "detail_outside_buffer": "Nje ya eneo linalolindwa",
    "detail_points": "Pointi {n}", "detail_your_words": "Ulichoandika",
    "detail_ai_title": "Ukaguzi wa picha ulichoona",
    "detail_ai_body": "Inaonekana kama: {what}. Uhakika: {level}.",
    "detail_ai_note": "Huu ni mtazamo wa kwanza wa kompyuta. Afisa ndiye anayeamua.",
    "confidence_high": "wa juu", "confidence_medium": "wa kati", "confidence_low": "wa chini",
    "wallet_join_title": "Pata zawadi kwa ripoti nzuri",
    "wallet_join_body": "Fungua akaunti bila malipo ili kukusanya pointi maafisa wanapothibitisha unachoripoti.",
    "wallet_join_action": "Fungua akaunti",
    "earn_report_received": "Ripoti imepokelewa", "earn_report_accepted": "Afisa ameikubali",
    "earn_report_verified": "Imethibitishwa eneoni", "earn_report_resolved": "Tatizo limetatuliwa",
    "wallet_rewards_empty": "Zawadi zitaonekana hapa ukiwa mtandaoni.", "wallet_requests": "Maombi yako",
    "reward_out": "Zimeisha kwa sasa",
    "redeem_confirm_title": "Utumie pointi zako?", "redeem_confirm_body": "{reward} inagharimu pointi {n}.",
    "redeem_confirm_action": "Tumia pointi", "redeem_done": "Ombi limetumwa. Utapata namba likikubaliwa.",
    "redeem_pending": "Linasubiri kukubaliwa", "redeem_approved": "Limekubaliwa. Onyesha namba hii kuchukua.",
    "redeem_rejected": "Halikukubaliwa. Pointi zimerudishwa.",
    "inbox_empty_body": "Habari kutoka timu ya mto na taarifa za ripoti zako zitaonekana hapa.",
    "inbox_kind_news": "Habari", "inbox_kind_alert": "Tahadhari", "inbox_kind_case": "Ripoti yako", "inbox_kind_update": "Sasisho la programu",
    "settings_signed_out": "Hujaingia. Bado unaweza kuripoti.",
    "settings_signed_out_note": "Umetoka. Ripoti zako zinabaki kwenye simu hii.",
    "settings_large_text_hint": "Hukuza maneno yote.",
    "settings_contrast_hint": "Maandishi na mipaka meusi zaidi, rahisi kwenye jua.",
    "settings_motion_hint": "Huzima michoro inayosogea.",
    "settings_vibrate_hint": "Mtetemo mfupi unapobonyeza vitufe muhimu.",
    "bot_send": "Tuma swali", "bot_go_report": "Ripoti sasa", "bot_go_settings": "Fungua mipangilio",
    "bot_a_fallback": "Sina uhakika na hilo. Jaribu mojawapo ya haya, au uliza kwa maneno mengine.",
    "bot_q_location": "Kwa nini mnahitaji mahali nilipo?", "bot_kw_location": "mahali, gps, wapi, eneo, ramani, nilipo",
    "bot_a_location": "Maafisa wanahitaji kufika mahali halisi, na programu hukagua kama ni ndani ya mita 100 zinazolindwa kando ya mto. Simu yako huongeza mahali yenyewe. Acha huduma ya mahali ikiwa imewashwa.",
    "bot_q_track": "Ripoti yangu inafanyiwa nini?", "bot_kw_track": "fuatilia, hali, maendeleo, nini kimetokea, ripoti yangu, taarifa, inafanyiwa",
    "bot_a_track": "Fungua Ripoti kuona kila moja na maendeleo yake. Kila ripoti ina namba inayoanza na RWZ. Ukiingia, pia utapata ujumbe afisa anapoishughulikia.",
    "bot_q_account": "Je, nahitaji akaunti?", "bot_kw_account": "akaunti, jisajili, ingia, nenosiri, jiunge, nahitaji akaunti",
    "bot_a_account": "Hapana. Kuripoti kunafanya kazi bila akaunti. Akaunti inakuwezesha kufuatilia ripoti zako kwenye simu yoyote na kupata pointi. Kama uliripoti kabla ya kujiunga, ripoti hizo huongezwa kwenye akaunti yako.",
    "bot_q_what": "Naweza kuripoti nini?", "bot_kw_what": "nini, aina, ujenzi, taka, mchanga, malisho, ng'ombe, kilimo, shamba, maji machafu, kukata, miti, kuripoti nini",
    "bot_a_what": "Chochote kinachoharibu mto au kingo zake: ujenzi, kilimo, kuchimba mchanga, mifugo kuchunga, maji machafu kuingia, kutupa taka, au kukata mimea. Kama huna uhakika, ripoti tu. Ukaguzi wa picha na afisa wataamua.",
    "bot_q_buffer": "Eneo linalolindwa ni nini?", "bot_kw_buffer": "eneo, mita, 100, linalolindwa, umbali, sheria, karibu na mto",
    "bot_a_buffer": "Sheria inalinda ardhi iliyo ndani ya mita 100 kutoka kiwango cha juu cha maji ya mto. Ujenzi na shughuli nyingine zenye madhara haziruhusiwi hapo. Programu inakupimia hili kutokana na mahali ulipo.",
    "bot_q_after": "Nani anaona ripoti yangu?", "bot_kw_after": "nani anaona, afisa, nema, halmashauri, mamlaka, polisi, anaona ripoti",
    "bot_a_after": "Maafisa wa mazingira wa Jiji la Mbarara. Kwanza kompyuta huangalia picha na kukisia inaonyesha nini. Kisha afisa huikagua, anaweza kutembelea eneo, na kuandika kilichofanyika.",
    "bot_q_voice": "Naweza kuongea badala ya kuandika?", "bot_kw_voice": "sauti, kuongea, kusema, rekodi, siwezi kuandika, siwezi kusoma",
    "bot_a_voice": "Ndiyo. Baada ya kupiga picha, gusa maikrofoni na useme unachokiona, kwa lugha yoyote. Gusa mraba kusimamisha.",
    "bot_q_language": "Ninabadilishaje lugha?", "bot_kw_language": "lugha, kiingereza, kiswahili, runyankore, tafsiri, ninabadilishaje",
    "bot_a_language": "Fungua Mipangilio na uchague lugha yako. Pia unaweza kukuza maandishi hapo.",
    "bot_q_safety": "Je, ni salama kupiga picha?", "bot_kw_safety": "hatari, tishio, shambulio, salama kupiga, naogopa kupiga",
    "bot_a_safety": "Usalama wako kwanza. Piga picha ukiwa mbali na usibishane na mtu yeyote. Ukihisi huko salama, ondoka na uripoti baadaye.",
    "cases_title": "Kesi", "cases_mine": "Nilizopewa", "cases_waiting": "Zinasubiri ukaguzi",
    "cases_offline": "Hakuna intaneti. Inaonyesha orodha ya mwisho iliyohifadhiwa.",
    "cases_empty_title": "Hakuna kesi hapa", "cases_empty_body": "Kesi mpya huonekana mara tu zinapogawiwa.",
    "case_urgent": "Dharura", "case_directions": "Maelekezo ya kufika eneo",
    "case_distance_in": "Mita {n} kutoka ukingoni, ndani ya eneo", "case_distance_out": "Mita {n} kutoka ukingoni, nje ya eneo",
    "case_reporter_words": "Maneno ya mtoa ripoti", "case_ai_title": "Ukaguzi wa picha (ushauri tu)",
    "case_ai_none": "Ukaguzi wa picha haukufanyika. Kagua ushahidi mwenyewe.",
    "case_use_portal": "Hatua nyingine za kesi hii ziko kwenye tovuti ya maafisa.",
    "case_file_finding": "Wasilisha matokeo ya eneo", "case_accept": "Kubali", "case_reject": "Kataa",
    "case_reason": "Sababu kwa mtoa ripoti", "case_save": "Hifadhi", "case_saved": "Imehifadhiwa.", "case_finding_filed": "Matokeo ya eneo yamewasilishwa.",
    "finding_confirmed": "Imethibitishwa", "finding_not_confirmed": "Haijathibitishwa", "finding_note": "Ulichokikuta",
    "finding_add_photo": "Ongeza picha ya eneo", "finding_photo_added": "Picha imeongezwa", "finding_submit": "Wasilisha matokeo",
})

# Runyankore, second batch. Still a rough draft written without a native speaker:
# treat every line as a suggestion to correct, using tools/translations/nyn.csv.
NYN.update({
    "nav_home": "Omuka", "report_send": "Yohereza ripoota", "sent_title": "Ripoota yaayoherezibwa",
    "cat_waste_dumping": "Okunaga oburofa", "settings_title": "Enteekateeka",
    "welcome_body": "Nookibaasa kukihindura bwanyima omu Nteekateeka.",
    "home_help": "Buuza omuhabuzi", "home_settings": "Enteekateeka",
    "home_no_reports": "Tihariho", "home_points": "Obubonero",
    "sync_ok": "Byona byayoherezibwa.", "sync_offline": "Tihariho intaneeti. Nookibaasa kuripoota.",
    "sync_waiting": "Ebiikirwe aha simu", "report_location_ok": "Omwanya gwateebwaho",
    "report_location_retry": "Garukamu ogyezeho", "sent_retry": "Garukamu ogyezeho",
    "sent_body": "Abakungu nibabaasa kugireeba hati. Webare kurinda omugyera.",
    "sent_saved_body": "Tihariho intaneeti hati. Ebiikirwe gye aha simu egi, neija kwoherezibwa waatunga intaneeti.",
    "auth_signin_title": "Yingira", "auth_signin_action": "Yingira", "auth_name": "Eiziina ryawe",
    "auth_identifier": "Enamba y'esimu nari email", "auth_password": "Ekigambo ky'ekihama",
    "reports_title": "Ripoota zangye", "inbox_title": "Amakuru", "inbox_new": "Ekisya",
    "settings_help": "Obuhwezi", "settings_guide": "Buuza omuhabuzi", "bot_title": "Omuhabuzi",
    "status_resolved": "Kyahwa", "status_accepted": "Yaikirizibwa",
    "tour_report_title": "Tandikira aha", "tour_help_title": "Nooyenda obuhwezi?",
    "verify_done": "Kyahamibwa. Webare.",
})

LANGS = {"en": ("English", EN, "Source of truth. Every key must exist here."),
         "sw": ("Kiswahili", SW, "Complete. Translated without a native speaker; have one read it through before release."),
         "nyn": ("Runyankore", NYN, "ROUGH DRAFT of core strings, written without a native speaker. Missing keys fall back to English. Correct and complete it in tools/translations/nyn.csv before release.")}


def apply_sheets() -> None:
    """A translator's spreadsheet (tools/translations/<code>.csv) overrides the built-in text."""
    for code, (_, table, _) in LANGS.items():
        sheet = SHEETS / f"{code}.csv"
        if code == "en" or not sheet.exists():
            continue
        with sheet.open(encoding="utf-8-sig", newline="") as handle:
            for row in csv.DictReader(handle):
                text = (row.get("translation") or "").strip()
                if text and row.get("key") in EN:
                    table[row["key"]] = text


def export(code: str) -> None:
    """Writes a spreadsheet a translator can fill in with Excel or Google Sheets."""
    SHEETS.mkdir(parents=True, exist_ok=True)
    table = LANGS[code][1]
    path = SHEETS / f"{code}.csv"
    with path.open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["key", "english", "translation"])
        for key, english in EN.items():
            writer.writerow([key, english, table.get(key, "")])
    print(f"{path.relative_to(ROOT)}: {sum(k in table for k in EN)} of {len(EN)} filled. "
          "Edit the translation column, keep {curly} words unchanged, then run this script again.")


def write():
    OUT.mkdir(parents=True, exist_ok=True)
    for code, (name, table, note) in LANGS.items():
        lines = ['<?xml version="1.0" encoding="utf-8"?>', f"<!-- EcoGuard dictionary: {name}. {note}",
                 "     Generated by tools/build_dictionaries.py. {curly} words are filled in by the app; keep them as they are. -->",
                 f'<resources lang="{code}" name="{name}">']
        lines += [f'  <string name="{k}">{escape(v)}</string>' for k, v in table.items()]
        lines.append("</resources>")
        (OUT / f"{code}.xml").write_text("\n".join(lines) + "\n", encoding="utf-8")
        print(f"{code}.xml: {len(table)} strings ({round(100 * len(table) / len(EN))}% of English)")


def check() -> int:
    used: set[str] = set()
    for path in (ROOT / "mobile" / "lib").rglob("*.dart"):
        text = path.read_text(encoding="utf-8")
        used |= set(re.findall(r"""\bt\(\s*'([a-z0-9_]+)'""", text))
        used |= set(re.findall(r"""[?:]\s*'([a-z]+_[a-z0-9_]+)'""", text))
        used |= set(re.findall(r"""(?:titleKey|bodyKey|routeLabelKey|key): '([a-z0-9_]+)'""", text))
    ui_prefixes = ("auth_", "sent_", "voice_", "report_step", "report_next", "report_need", "report_location", "tour_", "finding_",
                   "home_", "confidence_", "sync_", "status_", "sponsored", "error_", "redeem_", "inbox_", "case_", "cases_")
    used = {k for k in used if k in EN or k.startswith(ui_prefixes)}
    used |= {f"cat_{c}" for c in re.findall(r"ReportCategory\('([a-z_]+)'", (ROOT / "mobile/lib/domain/categories.dart").read_text())}
    for topic in re.findall(r"GuideTopic\('([a-z]+)'", (ROOT / "mobile/lib/features/assistant/assistant_engine.dart").read_text()):
        used |= {f"bot_q_{topic}", f"bot_a_{topic}", f"bot_kw_{topic}"}
    missing = sorted(used - EN.keys())
    extra = [k for code, (_, table, _) in LANGS.items() for k in table if k not in EN]
    placeholders = [f"{code}:{k}" for code, (_, table, _) in LANGS.items() for k, v in table.items()
                    if set(re.findall(r"{(\w+)}", v)) != set(re.findall(r"{(\w+)}", EN.get(k, v)))]
    for label, items in (("used in code but missing from English", missing), ("not in English", extra), ("placeholder mismatch", placeholders)):
        if items:
            print(f"{label}: {items}")
    return 1 if (missing or extra or placeholders) else 0


if __name__ == "__main__":
    apply_sheets()
    if "--export" in sys.argv:
        export(sys.argv[sys.argv.index("--export") + 1])
        sys.exit(0)
    if "--check" in sys.argv:
        sys.exit(check())
    write()
