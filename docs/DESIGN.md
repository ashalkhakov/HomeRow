# Design

HomeRow's objects are designed by their responsibilities (Wirfs-Brock and
Wilkerson's Responsibility-Driven Design; Wirfs-Brock and McKean, *Object
Design: Roles, Responsibilities, and Collaborations*). Each responsibility,
something an object knows, does or decides, has one owner: the object that
holds the information it needs. Others ask that object; they do not work it
out again.

`HomeRow/Engine/` is Foundation only: everything a typing test, a course or
a layout decides is there, and the test bundle compiles it without a window.

## Roles

| Role | Here |
|---|---|
| **Information holder** knows facts and answers questions about them | `HRTestSession` (one run: target, input, clock), `HRKeyboardLayout` (where a character is, which finger types it), `HRLanguage`, `HRTestConfiguration`, `HRTheme`, `HRTestSummary`, `HRLessonTally` |
| **Structurer** keeps objects and the links between them | `HRPacks` (languages, layouts, courses), `HRCodeLibrary`, `HRResultStore` (results on disk), `HRTestResult`, `HRCourseProgress`, `HRLessonRecord` (its rows) |
| **Service provider** does one kind of work on request | `HRTextSource`s (words, fixed text), `HRStatistics`, `HRWeakSpots`, `HRReplay`, `HRTypScript`, `HRTextMateGrammar`, `HRSoundPlayer`, `HRStoreMigration` |
| **Controller** decides what happens next | `HRCourseRun` (a lesson's rules), the activities (`HRFreeTestActivity`, `HRCourseActivity`, `HRCodeActivity`) |
| **Coordinator** passes events between others | `HRAppDelegate` (launch, menus, which activity is on), `HRStage` (the typing surface's parts), `HRSync` (CloudKit, the account and the store) |
| **Interfacer** turns objects into what a person sees, and back; or stands before something outside | `HRCloudAccount` (the server, and who is signed in to it), `HRTestView`, `HRResultsView`, `HRKeyboardView`, `HRHandsView`, `HRKeyboardDock`, `HRControlBar`, `HRMenuController`, the window controllers |

## Where a responsibility goes

- **What a keyboard layout says** (where a character is, which finger
  types it, whether it needs Shift and which hand holds it) is
  `HRKeyboardLayout`'s. The keyboard lights the keys from it, and the hands
  light the fingers.
- **What a run came to** (speed, accuracy, what was typed wrong) is
  `HRTestSession`'s and `HRTestSummary`'s; whether a lesson's exercise is
  done again is `HRCourseRun`'s.
- **What is typed next and what becomes of it** is the activity's that is
  on; the stage shows it and reports keystrokes back.
- **What a newcomer is taught first** is `HRFirstSteps`': its pages and
  drills come from the layout's home keys, so they fit any layout; the
  course activity walks through them before the first course.
- **Colours** are the theme's: the typing surface's, and one tint per
  finger that the keyboard and the hands share.
- **Data on disk** (results, places in courses) goes through
  `HRResultStore`; packs through `HRPacks`. What a row is made of, what it
  says and how rows of several computers are put together is the row's class'
  (`HRManagedObjects`).
- **A free C function** is only for a value's arithmetic or what belongs to
  no object.

## Cards

### App model (`HRAppModel`)
- **Knows:** the test configuration, the result store, the packs.
- **Makes:** itself at launch; nothing else reads the configuration's
  defaults key or opens the store.

### Activity (`HRActivity` and its kinds)
- **Knows:** its own place: which lesson, which file, which text.
- **Decides:** what the next session is, and what follows a result.
- **Does:** builds sessions, puts them on the stage, records results.
- **Collaborates with:** `HRStage`, `HRResultStore`, `HRCourseRun`.

### First steps (`HRFirstSteps`, `HRFirstStep`)
- **Knows:** for a layout, the steps of the guided start: pages (the home
  row, the bumps on F and J, the thumbs on Space, the keys above and below)
  and the drills between them, each with the keys it shows.
- **Decides:** the home keys of a layout, and the keys above and below them
  that the same finger types.
- **Collaborates with:** `HRKeyboardLayout`; `HRCourseActivity` presents
  the steps and remembers that they were taken.

### Stage (`HRStage`)
- **Knows:** the typing view, the results panel, the live numbers, the clock.
- **Does:** shows a session and its result; passes keystrokes on; plays the
  sounds and the pace caret.
- **Collaborates with:** `HRTestView`, `HRResultsView`, the activity.

### Test session (`HRTestSession`)
- **Knows:** the target text, what has been typed, when each key came.
- **Decides:** what is expected next, what is correct.

### Keyboard layout (`HRKeyboardLayout`)
- **Knows:** each key's characters and finger; the board's geometry.
- **Decides:** where a character is, whether it needs Shift and which hand
  holds it, which fingers type an input; says which finger a key is ("S is
  your left ring finger.").

### Keyboard dock (`HRKeyboardDock`)
- **Knows:** the window, the keyboard, the hands, the typing and results
  views.
- **Decides:** whether the keyboard shows; the room the window makes for it.
- **Does:** loads the hands (Hands.xib); lays out the keyboard over the
  hands; lights the next key on both, or on a page the keys it talks about;
  after a wrong key, names the finger that should have pressed it and makes
  it blink.
- **Collaborates with:** `HRKeyboardView`, `HRHandsView`, `HRKeyboardLayout`.

### Keyboard view (`HRKeyboardView`)
- **Does:** draws the layout's board, keys tinted by finger, the next key
  lit; says how high and wide its board is at a width.

### Hands view (`HRHandsView`)
- **Knows:** the two hand drawings (UDSVGKit documents), the lit fingers,
  the note between the hands.
- **Does:** places each hand under its home keys; tints each finger its
  keys' colour and lights the fingers that type the next key; shows a note
  for a few seconds; blinks the fingers it is given.
- **Collaborates with:** `HRTheme`; UDSVGKit draws.

### Theme (`HRTheme`)
- **Knows:** the surface's colours, one tint per finger, the fonts.
- **Does:** reads a theme's plist; writes a colour as hex.

### Result store (`HRResultStore`)
- **Knows:** the Core Data stack (Apple's, or FreeCoreData on GNUstep), the
  CloudKit container it is mirrored to, if any, and which computer this is.
- **Does:** saves results and places in courses; answers the statistics;
  opens anew when syncing is turned on or off; takes in what came from
  another computer, or being emptied for another account's rows, and tells
  whoever shows it.
- **Collaborates with:** its rows, `HRStoreMigration`.

### Test result (`HRTestResult`)
- **Knows:** one test: when, what, how fast, the counts of each key, the uuid
  it goes by everywhere.
- **Decides:** whether it can be a personal best; which of two copies of a
  result goes, the same on every computer.
- **Does:** makes itself of a summary or of an exchange record; gives itself
  as one.

### Course progress and lesson record (`HRCourseProgress`, `HRLessonRecord`)
- **Know:** one computer's place in a course, and what came of one lesson
  there. No computer writes another's row, so none overwrites another.
- **Decide:** which place is the current one (touched last); what a finished
  lesson changes.
- **Collaborate with:** `HRLessonTally`, a lesson's records from every
  computer put together.

### Store migration (`HRStoreMigration`)
- **Knows:** every version of the model.
- **Does:** brings an older store to the current one, its key counts and
  lesson records with it; keeps the old file.

### Sync (`HRSync`)
- **Knows:** whether this copy can sync, whether it is wanted, whose the
  results here are, and how it stands.
- **Decides:** when it can be turned on (somebody is signed in); that it is
  off before the account goes, so that no results go with it; when turning it
  on would replace the results here.
- **Does:** turns it on and off; hears from CloudKit, and has the store take
  in what came; says how it stands in a line.
- **Collaborates with:** `HRResultStore`, `HRCloudAccount`;
  `HRPreferencesWindowController` shows it, and asks before results are
  replaced.

### Cloud account (`HRCloudAccount`)
- **Knows:** the server's address, how one signs in there, who is signed in,
  the code to enter while signing in. There is none with iCloud, where all of
  it is the system's.
- **Does:** takes an address as it is typed; asks the server; signs in and
  out; says in a line what is to be done.
- **Collaborates with:** FreeCloudKit's `CKContainer`.

### Packs (`HRPacks`)
- **Knows:** where the languages, layouts and courses are, and what it has
  read of them.
