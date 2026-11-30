/// User-facing English text in one place, so a Nepali translation can be
/// added later by swapping this class for a localized lookup without
/// touching the screens.
abstract final class S {
  static const appName = 'BHET';
  static const tagline = 'Meet people with clear intent';

  // Generic
  static const next = 'Next';
  static const back = 'Back';
  static const skip = 'Skip';
  static const tryAgain = 'Try again';
  static const continueLabel = 'Continue';
  static const loading = 'Loading';
  static const showPassword = 'Show password';
  static const hidePassword = 'Hide password';
  static const somethingWentWrong = 'Something went wrong';

  // Onboarding
  static const onboarding1Title = 'Friends or dating: you choose';
  static const onboarding1Body =
      'Everyone on BHET picks an intention, Friends or Dating, so you always know what someone is looking for.';
  static const onboarding2Title = 'Your location stays private';
  static const onboarding2Body =
      'Others only see your area (for example "Lalitpur") and a rough distance like "within 5 km". BHET never asks for GPS.';
  static const onboarding3Title = 'Safety is always one tap away';
  static const onboarding3Body =
      'Block, report or hide anyone from their profile or your chat. Meet only at public venues and share your plan with someone you trust.';
  static const getStarted = 'Get started';
  static const haveAccount = 'I already have an account';
  static String pageOf(int page, int total) => 'Page $page of $total';

  // Age gate
  static const ageGateTitle = 'When were you born?';
  static const ageGateBody =
      'BHET is for adults. Your date of birth is used to check that you are 18 or older. Others see your age, never your birthday.';
  static const chooseDateOfBirth = 'Choose date of birth';
  static const dateOfBirth = 'Date of birth';
  static String yourAge(int age) => 'You are $age';
  static const underAgeTitle = 'BHET is for adults only';
  static const underAgeBody =
      'You need to be 18 or older to use BHET. Thank you for being honest. We hope to see you when you are 18.';
  static const backToStart = 'Back to start';

  // Auth
  static const email = 'Email';
  static const password = 'Password';
  static const newPassword = 'New password';
  static const currentPassword = 'Current password';
  static const confirmPassword = 'Confirm password';
  static const passwordHint =
      'At least 8 characters, with a letter and a number';
  static const createAccount = 'Create account';
  static const createAccountTitle = 'Create your account';
  static const logIn = 'Log in';
  static const logInTitle = 'Welcome back';
  static const logOut = 'Log out';
  static const logOutBody = 'You can log in again at any time.';
  static const cancel = 'Cancel';
  static const forgotPassword = 'Forgot password?';
  static const noAccount = 'New to BHET? Create an account';
  static const verifyTitle = 'Check your email';
  static String verifyBody(String email) =>
      'Enter the 6-digit code we sent to $email.';
  static const code = '6-digit code';
  static const verify = 'Verify';
  static const resendCode = 'Send a new code';
  static String resendIn(int seconds) => 'Send a new code in ${seconds}s';
  static const codeSent =
      'If the address is registered, a new code is on its way.';
  static const emailVerified = 'Email verified. Log in to continue.';
  static const missingEmailLink =
      'This screen needs your email address. Log in or sign up again to get a new code.';
  static const forgotTitle = 'Reset your password';
  static const forgotBody =
      'Enter your email and we will send you a 6-digit code.';
  static const sendCode = 'Send code';
  static const resetTitle = 'Choose a new password';
  static String resetBody(String email) =>
      'Enter the code sent to $email and your new password.';
  static const resetPassword = 'Reset password';
  static const passwordResetDone =
      'Password changed. Log in with your new password.';
  static const changePassword = 'Change password';
  static const passwordChanged =
      'Password changed. Other devices were signed out.';
  static String devOtp(String code) =>
      'Development build: your code is $code (email is simulated).';

  // Validation
  static const emailRequired = 'Enter your email';
  static const emailInvalid = 'Enter a valid email address';
  static const passwordRequired = 'Enter your password';
  static const passwordTooShort = 'Use at least 8 characters';
  static const passwordNeedsLetter = 'Add at least one letter';
  static const passwordNeedsNumber = 'Add at least one number';
  static const passwordTooLong = 'Use at most 72 bytes (about 72 characters)';
  static const passwordsDontMatch = 'Passwords do not match';
  static const codeInvalid = 'Enter the 6 digits from the email';
  static const dobRequired = 'Choose your date of birth';
  static const mustBeAdult = 'You must be 18 or older to use BHET';

  // Session
  static const sessionEnded = 'Your session has ended. Please log in again.';

  // Navigation
  static const tabDiscover = 'Discover';
  static const tabConnections = 'Connections';
  static const tabProfile = 'Profile';

  // Profile setup
  static const setupTitle = 'Set up your profile';
  static const editProfileTitle = 'Edit profile';
  static String stepOf(int step, int total) => 'Step $step of $total';
  static const stepBasics = 'About you';
  static const stepIntention = 'What are you here for?';
  static const stepInterests = 'Your interests';
  static const stepPhotosArea = 'Photos and area';
  static const displayName = 'Display name';
  static const displayNameHelp =
      'The name others see. Your email is never shown.';
  static const displayNameRequired = 'Enter a name of at least 2 characters';
  static const displayNameInvalid =
      "Use letters, numbers, spaces and . ' - only";
  static const gender = 'Gender';
  static const genderRequired = 'Choose an option';
  static const bio = 'Bio (optional)';
  static const bioHelp =
      'A few words about you. Do not include your address or phone number.';
  static const intentionHelp =
      'Your choice is shown on your profile so everyone knows what you are looking for. You can change it later.';
  static const friendsDescription =
      'Meet new people for activities, chats and company.';
  static const datingDescription = 'Meet someone for a relationship.';
  static const chooseIntention = 'Choose Friends or Dating';
  static String interestsSelected(int count) =>
      '$count selected (choose 3 to 10)';
  static const interestsHelp = 'Shared interests decide who you see first.';
  static const interestsRange = 'Choose between 3 and 10 interests';
  static const area = 'Your area';
  static const areaHelp =
      'Others see only this area (for example "Jawalakhel, Lalitpur") and a rough distance. Never your exact location.';
  static const areaRequired = 'Choose your area';
  static const showArea = 'Show my neighbourhood';
  static const showAreaHelp = 'When off, others see only your city.';
  static const photos = 'Photos (optional, up to 4)';
  static const photosHelp =
      'The first photo is the one people see first. Location and camera details are removed when you upload.';
  static const addPhoto = 'Add photo';
  static const fromGallery = 'Choose from gallery';
  static const fromCamera = 'Take a photo';
  static const deletePhoto = 'Delete photo';
  static const makeMainPhoto = 'Make main photo';
  static const mainPhoto = 'Main photo';
  static const finish = 'Finish';
  static const save = 'Save';
  static const saved = 'Saved';

  // Preferences
  static const preferencesTitle = 'Discovery preferences';
  static const preferencesSetupBody =
      'Choose who you would like to see. You can change this any time.';
  static const showMe = 'Show me people looking for';
  static const ageRange = 'Age range';
  static String ageRangeValue(int min, int max) => '$min to $max';
  static const distance = 'Distance';
  static const distanceHelp =
      'Measured between area centres, never between people.';
  static const genders = 'Show';
  static const everyone = 'Everyone';
  static const startDiscovering = 'Start discovering';

  // Discovery
  static const whyShown = "Why you're seeing this";
  static const like = 'Like';
  static const pass = 'Pass';
  static const hide = 'Hide';
  static String likeLabel(String name) => 'Like $name';
  static String passLabel(String name) => 'Pass on $name';
  static String hideLabel(String name) =>
      'Hide $name. You will never see them again';
  static const hidden = 'Hidden. You will not see this person again.';
  static const noOneNew = 'No one new right now';
  static const noOneNewBody =
      'You have seen everyone who matches your preferences. Try widening them or check back later.';
  static const adjustPreferences = 'Adjust preferences';
  static const refresh = 'Refresh';
  static String ageAndArea(int age, String? area) =>
      area == null ? '$age' : '$age · $area';
  static const sharedInterests = 'Shared interests';
  static const aboutThem = 'About';

  // Mutual + connections
  static const itsMutual = "It's mutual!";
  static String mutualBody(String name) => 'You and $name like each other.';
  static const icebreakers = 'Conversation starters';
  static const keepDiscovering = 'Keep discovering';
  static const noConnections = 'No connections yet';
  static const noConnectionsBody =
      'When someone you like likes you back, they appear here.';
  static const sayHello = 'New connection: say hello';
  static String unread(int count) =>
      count == 1 ? '1 unread message' : '$count unread messages';
  static const connectedSince = 'Connected';

  // Profile tab
  static const myProfile = 'My profile';
  static const profileHidden =
      'Your profile is hidden from discovery until it is complete.';
  static const notSet = 'Not set';

  // Navigation (Phase 8)
  static const tabPlans = 'Plans';

  // Chat
  static const messageHint = 'Message';
  static const send = 'Send';
  static const sending = 'Sending';
  static const notSent = 'Not sent';
  static const retry = 'Retry';
  static const discard = 'Delete';
  static const seen = 'Seen';
  static const loadOlder = 'Load earlier messages';
  static String typing(String name) => '$name is typing';
  static const connecting = 'Connecting… Messages still send.';
  static const chatEmpty = 'Say hello! Tap a starter to use it:';
  static const chatEnded = 'This chat has ended.';
  static const chatEndedBlocked =
      'You blocked this person. The chat has ended.';
  static const chatEndedUnavailable =
      'This person is not available right now. The chat is paused.';
  static const viewProfile = 'View profile';
  static String messageFrom(String name, String body, String time) =>
      '$name: $body. $time';
  static String myMessage(String body, String time, String status) =>
      'You: $body. $time. $status';
  static const sent = 'Sent';

  // Meetups
  static const planMeetup = 'Plan a meetup';
  static const proposeChange = 'Propose a change';
  static const exactLocationNeverShared =
      'Exact location is never shared. Choose a public venue.';
  static const chooseVenue = 'Choose a public venue';
  static const venueRequired = 'Choose a venue';
  static const anyArea = 'Any area';
  static const allCategories = 'All';
  static const noVenues = 'No venues here';
  static const noVenuesBody = 'Try another area or category.';
  static const date = 'Date';
  static const time = 'Time';
  static const chooseDate = 'Choose a date';
  static const chooseTime = 'Choose a time';
  static const timeTooSoon = 'Choose a time at least 15 minutes from now';
  static const timeTooLate = 'Choose a date within the next 90 days';
  static const meetupNote = 'Note (optional)';
  static const meetupNoteHelp =
      'For example what you will wear. Do not include your address or phone number.';
  static const sendProposal = 'Send proposal';
  static const proposalSent = 'Proposal sent';
  static const meetupTitle = 'Meetup plan';
  static String meetupWith(String name) => 'With $name';
  static const accept = 'Accept';
  static const decline = 'Decline';
  static const cancelPlan = 'Cancel plan';
  static const withdraw = 'Withdraw proposal';
  static const markCompleted = 'Mark as completed';
  static const shareMyPlan = 'Share my plan';
  static const shareWithTrusted =
      'Send it to someone you trust. BHET never shares your live location.';
  static String suggestedContacts(String names) =>
      'Your trusted contacts: $names';
  static const noTrustedContacts =
      'Tip: add trusted contacts and they are suggested here.';
  static const manageTrustedContacts = 'Manage trusted contacts';
  static const share = 'Share';
  static const accepted = 'Accepted. See you there!';
  static const declined = 'Declined';
  static const cancelled = 'Plan cancelled';
  static const completed = 'Marked as completed';
  static const theyProposed = 'They are waiting for your answer';
  static const waitingForAnswer = 'Waiting for their answer';
  static const noPlans = 'No plans yet';
  static const noPlansBody =
      'Plan a meetup from a chat. Only public venues can be chosen.';
  static const cancelPlanQuestion = 'Cancel this plan?';
  static const cancelPlanBody = 'The other person will be told.';
  static const keepPlan = 'Keep plan';
  static const when = 'When';
  static const openChat = 'Open chat';
  static const sayHelloAction = 'Say hello';

  // Safety
  static const safety = 'Safety';
  static String safetyFor(String name) => 'Safety options for $name';
  static const hideOption = 'Hide';
  static const hideOptionBody = 'You will never see each other again.';
  static const unmatch = 'Unmatch';
  static const unmatchBody = 'End the connection and the chat.';
  static const block = 'Block';
  static const blockBody =
      'They can no longer find you, message you or plan with you.';
  static const report = 'Report';
  static const reportBody = 'Tell our team. They will not know it was you.';
  static const safetyTips = 'Safety tips';
  static const safetyTipsBody = 'How to meet safely and get help.';
  static String unmatchQuestion(String name) => 'Unmatch $name?';
  static const unmatchConfirmBody =
      'Your chat and plans with them end. You will not see each other again.';
  static String blockQuestion(String name) => 'Block $name?';
  static const blockConfirmBody =
      'They will not be told. Your chat and plans with them end, and you will never see each other again. You can unblock later in Blocked users.';
  static String unmatched(String name) => 'You unmatched $name';
  static String blocked(String name) => '$name is blocked';
  static String reportTitle(String name) => 'Report $name';
  static const reportReason = 'What happened?';
  static const reportReasonRequired = 'Choose a reason';
  static const reportDetails = 'Details (optional)';
  static const reportDetailsHelp =
      'What happened, and when. Our team reads every report.';
  static const alsoBlock = 'Also block this person';
  static const sendReport = 'Send report';
  static const reportSent = 'Report sent. Thank you for keeping BHET safe.';
  static const reportSentBlocked =
      'Report sent and the person is blocked. Thank you.';
  static const blockedUsers = 'Blocked users';
  static const noBlockedUsers = 'No one is blocked';
  static const noBlockedUsersBody =
      'People you block are listed here. You can unblock them at any time.';
  static const unblock = 'Unblock';
  static String unblockQuestion(String name) => 'Unblock $name?';
  static const unblockBody =
      'They may appear in discovery again. Your old chat stays closed.';
  static String unblocked(String name) => '$name is unblocked';
  static String blockedOn(String date) => 'Blocked on $date';
  static const safetyCenter = 'Safety Center';
  static const safetyCenterIntro =
      'BHET is built so you stay in control. These tips help when you meet someone new.';
  static const emergency =
      'In an emergency in Nepal, call Police 100 (Tourist Police 1144).';
  static const tips = <(String, String)>[
    (
      'Meet in public',
      'Plans can only use public venues such as cafes, parks and museums. Stay in the public area.',
    ),
    (
      'Tell someone you trust',
      'Use "Share my plan" on an accepted meetup to send the place and time to a trusted contact.',
    ),
    (
      'Keep your details private',
      'You never have to share your address, phone number or live location. Saying no is always fine.',
    ),
    (
      'Get there and back on your own',
      'Arrange your own transport so you can leave whenever you want.',
    ),
    (
      'Trust your feelings',
      'If something feels wrong, leave. You can unmatch, block or report anyone from their profile or your chat.',
    ),
  ];
  static const howToReport =
      'To report or block someone, tap the shield on their profile card or in your chat.';

  // Errors
  static const networkError =
      "Can't reach BHET. Check your internet connection. On a development build, the phone and the server must be on the same Wi-Fi.";
  static const timeoutError =
      'The server took too long to answer. Please try again.';
  static const serverError =
      'Something went wrong on our side. Please try again in a moment.';
  static const unknownError = 'Something went wrong. Please try again.';

  // Settings (Phase 9)
  static const settings = 'Settings';
  static const sectionAccount = 'Account';
  static const sectionPrivacy = 'Privacy';
  static const sectionAbout = 'About';
  static String othersSee(String label) => 'Others now see: $label.';
  static const showingNeighbourhood = 'Others now see your neighbourhood';
  static const showingCityOnly = 'Others now see only your city';
  static const noGps = 'No GPS, ever';
  static const noGpsBody =
      'BHET never asks for your location. Distances are measured between area centres.';
  static const trustedContactsSubtitle = 'Suggested when you share a plan';
  static const notifications = 'Notifications';
  static const notificationSettings = 'Notification settings';
  static const notificationSettingsSubtitle =
      'Messages, connections, plans, check-ins';
  static const appearance = 'Appearance';
  static const themeSystem = 'Same as phone';
  static const themeLight = 'Light';
  static const themeDark = 'Dark';
  static const yourData = 'Your data';
  static const aboutTitle = 'About BHET and privacy';

  // Trusted contacts
  static const trustedContacts = 'Trusted contacts';
  static const trustedContactsIntro =
      'Add up to 3 people you trust. BHET never contacts them. When you share an accepted meetup plan, they are suggested so you can send it in one tap.';
  static const noContactsYet = 'No trusted contacts yet.';
  static const addTrustedContact = 'Add a trusted contact';
  static const contactName = 'Name';
  static const contactNameHelp = 'For example "Didi" or "Ram dai".';
  static const contactPhone = 'Phone (optional if you add an email)';
  static const contactEmail = 'Email (optional)';
  static const addContact = 'Save contact';
  static const contactNameRequired = 'Enter a name';
  static const contactNameTooLong = 'Use at most 80 characters';
  static const contactPhoneInvalid =
      'Enter a valid phone number, for example +977 9812345678';
  static const contactReachRequired = 'Add a phone number or an email';
  static String contactAdded(String name) => '$name added';
  static String contactRemoved(String name) => '$name removed';
  static String removeContact(String name) => 'Remove $name';
  static String removeContactQuestion(String name) => 'Remove $name?';
  static const removeContactBody =
      'They will no longer be suggested when you share a plan. They are not told.';
  static const remove = 'Remove';
  static const contactLimitReached =
      'You have 3 trusted contacts, the most allowed. Remove one to add someone else.';

  // Notifications
  static const notificationsIntro =
      'Choose what BHET may tell you about. These settings are for this phone.';
  static const notificationsAllowed =
      'Notifications are allowed on this phone.';
  static const notificationsBlocked =
      'Your phone is blocking notifications from BHET, so you will not get safety check-ins.';
  static const allowNotifications = 'Allow notifications';
  static const openPhoneSettings = 'Open phone settings';
  static const pushNotifications = 'Push notifications';
  static const pushNotificationsHelp =
      'Alerts while BHET is closed. Off removes this phone from the push list.';
  static const pushUnavailable =
      'Push notifications are not set up in this build (Firebase is optional). While BHET is open or was used recently, you still get in-app alerts.';
  static const notifyMeAbout = 'Notify me about';
  static const checkinsOffWarning =
      'With safety check-ins off, BHET will not ask "Are you safe?" after a meetup. The Plans tab still shows the check-in.';
  static const notificationPrivacy =
      'Notifications never show message text, places or times, because others may see your lock screen.';
  static const notificationPromptTitle = 'Turn on notifications?';
  static const notificationPromptBody =
      'Get a safety check-in after each meetup and know when someone answers your plan. You choose which ones in Settings.';
  static const notNow = 'Not now';
  static const notifyMessageTitle = 'New message';
  static const notifyMessageBody = 'You have a new message on BHET';
  static String notifyConnectionBody(String? name) => name == null
      ? 'You have a new connection'
      : 'You and $name are now connected';
  static const notifyMeetupProposed = 'You have a new meetup proposal';
  static const notifyMeetupAccepted = 'Your meetup plan was accepted';
  static const notifyMeetupDeclined = 'Your meetup plan was declined';
  static const notifyCheckinBody =
      'How did your meetup go? Tap to mark it completed or get help.';

  // Safety check-in
  static const safetyCheckin = 'Safety check-in';
  static const areYouSafe = 'Are you safe?';
  static String checkinBody(String venue, String time) =>
      'Your meetup at $venue was planned for $time. Let us know how it went.';
  static const imSafe = "I'm safe: mark as completed";
  static const needHelp = 'I need help';
  static const gladYouAreSafe =
      'Glad you are safe. Meetup marked as completed.';
  static String checkinNotOpen(String status) =>
      'This plan is $status, so there is nothing to mark. If you need help, you can still get it here.';
  static const checkinDue =
      'Has your meetup happened? Mark it as completed, or get help if you need it.';
  static String checkinDueFor(String venue) =>
      'Are you safe? Check in on $venue';
  static String checkinFor(String venue) => 'Check in on your meetup at $venue';
  static const checkIn = 'Check in';
  static const getHelp = 'Get help';
  static const getHelpNow = 'Get help now';
  static const getHelpShareBody =
      'Send your plan (place, time and who you are meeting) to someone you trust. BHET never shares your live location.';

  // Offline
  static const offlineBanner =
      'You are offline. Saved screens still show; new changes will not be sent.';

  // Export my data
  static const exportData = 'Export my data';
  static const exportDataSubtitle = 'Download a copy as a JSON file';
  static const exportIntro =
      'Get a copy of everything BHET stores about you, as one JSON file you can save or send.';
  static const exportIncludesTitle = 'Included';
  static const exportIncludes = [
    'Account, profile, interests, photos and preferences',
    'Trusted contacts and devices (type and dates only)',
    'Likes, passes and hides you made',
    'Connections, every message, and meetup plans',
    'People you blocked, reports you filed, and your safety actions',
  ];
  static const exportExcludesTitle = 'Not included';
  static const exportExcludes =
      'Your password, login sessions and codes, and reports others filed about you (to protect them).';
  static const exportWarning =
      'The file contains your private messages. Only save or send it somewhere you trust.';
  static const downloadMyData = 'Download my data';
  static const downloadAgain = 'Download again';
  static const saveOrShareFile = 'Save or share the file';
  static String exportReady(String file, String size) =>
      'Your data is ready: $file ($size).';

  // Delete account
  static const deleteAccount = 'Delete account';
  static const deleteAccountSubtitle = 'Permanently remove your account';
  static const deleteAccountWarning =
      'Deleting your account is permanent and cannot be undone.';
  static const deletedTitle = 'Deleted at once';
  static const deletedList =
      'Your account, profile, photos, interests and preferences, your likes, connections, all messages and meetup plans, trusted contacts, blocks, sessions and devices. Your chats disappear for the other people too.';
  static const keptTitle = 'Kept without your name';
  static const keptList =
      'Safety reports stay for moderation, with your account reference removed.';
  static const exportFirst = 'Export my data first';
  static const deletePasswordHelp = 'Enter your password to confirm it is you.';
  static const deleteUnderstand =
      'I understand that my account and data are deleted for good';
  static const deleteUnderstandRequired = 'Tick this box to continue';
  static const deleteMyAccount = 'Delete my account';
  static const deleteAccountQuestion = 'Delete your account?';
  static const deleteAccountConfirmBody =
      'This is your last chance to keep it. Everything listed is deleted now.';
  static const keepAccount = 'Keep my account';
  static const deleteForever = 'Delete forever';
  static const accountDeleted =
      'Your account and data were deleted. Thank you for trying BHET.';

  // About and privacy
  static const aboutSections = <(String, String)>[
    (
      'What BHET is',
      'A social discovery app for adults who want friends or dating, with a clear intention on every profile, cards that explain why you see someone, and meetups at public venues only.',
    ),
    (
      'Your location stays private',
      'BHET never uses GPS. Others see only the area you chose (or just the city) and a rough distance band measured between area centres.',
    ),
    (
      'Your photos',
      'Photos are re-encoded on upload and all location and camera details (EXIF, GPS) are removed.',
    ),
    (
      'Your control',
      'Block, report, hide or unmatch anyone from their profile or your chat. Export your data or delete your account at any time in Settings.',
    ),
    (
      'What this version does not do',
      'There is no ID or age verification: age comes from the date of birth you enter. In development builds, email codes are shown on screen instead of being emailed. There are no payments, no AI matching and no live location tracking.',
    ),
  ];
  static const universityProject =
      'BHET MVP, built for CIS099-2 Mobile Application Development.';
}
