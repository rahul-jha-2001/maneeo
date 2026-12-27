export const en = {
  "common": {
    "choose": "Choose…",
    "phone": "Phone number",
    "name": "Name",
    "flat": "Flat",
    "block": "Block",
    "status": "Status",
    "save": "Save",
    "saved": "Saved",
    "add": "Add",
    "edit": "Edit",
    "remove": "Remove",
    "cancel": "Cancel",
    "close": "Close",
    "loading": "Loading…",
    "retry": "Try again",
    "more": "Show more",
    "all": "All",
    "yes": "Yes",
    "no": "No",
    "active": "Active",
    "inactive": "Not in use",
    "optional": "Optional",
    "search": "Search",
    "noPhone": "Search by name, not by phone number.",
    "from": "From",
    "to": "To",
    "back": "Back to the list",
    "photo": "Photo",
    "addPhotos": "Add photos (up to 5)",
    "note": "Note"
  },
  "login": {
    "intro": "Log in with the phone number your office added.",
    "send": "Send code",
    "code": "6-digit code",
    "verify": "Log in",
    "changeNumber": "Use another number",
    "sendFailed": "Could not send the code. Check the number and try again.",
    "codeFailed": "That code did not work. Try again."
  },
  "errors": {
    "required": "Fill this in.",
    "badPhone": "Enter a 10-digit mobile number.",
    "badCode": "Enter the 6 digits.",
    "badPin": "The PIN must be 6 digits.",
    "badNumber": "Enter a number in the allowed range.",
    "badDate": "Choose a valid date.",
    "badPincode": "Enter 6 digits."
  },
  "apiErrors": {
    "offline": "No connection. Check the internet and try again.",
    "server_error": "Something went wrong. Try again.",
    "validation_error": "Check the details you entered.",
    "request_changed": "Someone else changed this request. You now see the latest. Check it and try again.",
    "status_not_allowed": "This request can no longer move to that step.",
    "last_admin": "Add another admin before removing this one.",
    "last_owner": "Add another owner before removing this one.",
    "import_has_problems": "The sheet still has problems. Fix them and upload it again.",
    "invalid_phone": "Enter a 10-digit mobile number.",
    "payload_too_large": "That file is too big.",
    "unsupported_media_type": "That type of file cannot be used."
  },
  "nav": {
    "today": "Today",
    "requests": "Requests",
    "gate": "Gate register",
    "flats": "Flats",
    "import": "Import",
    "staff": "Staff",
    "daily-help": "Daily help",
    "gate-phones": "Gate phones",
    "settings": "Settings",
    "properties": "All properties",
    "property": "Property",
    "menu": "Menu",
    "language": "Language",
    "logout": "Log out",
    "skip": "Skip to the page"
  },
  "home": {
    "noWork": "This website is for the office. Use the phone app.",
    "notAllowed": "You cannot open this page."
  },
  "requestStatus": {
    "queued": "New",
    "assigned": "Assigned",
    "visited": "Visited",
    "waiting": "Waiting",
    "done": "Done",
    "closed": "Closed",
    "cancelled": "Cancelled"
  },
  "waitingFor": {
    "part": "Waiting for a part",
    "resident": "Waiting for the resident",
    "vendor": "Waiting for a vendor",
    "approval": "Waiting for approval"
  },
  "requests": {
    "board": "Board",
    "list": "List",
    "category": "Category",
    "overdueOnly": "Overdue only",
    "overdue": "Overdue",
    "urgent": "Urgent",
    "due": "Due {{at}}",
    "expected": "Expected {{on}}",
    "noWorker": "No worker yet",
    "worker": "Worker",
    "request": "Request",
    "place": "Place",
    "raised": "Raised",
    "raisedBy": "Raised by",
    "rating": "Rating",
    "empty": "No requests match.",
    "columnEmpty": "None",
    "assign": "Assign worker",
    "reassign": "Change worker",
    "chooseWorker": "Choose a worker",
    "workerOption": "{{name}}, {{count}} open jobs",
    "doesThis": "Does this work",
    "others": "Others",
    "noWorkers": "No workers yet. Add them on the Staff page.",
    "changeStatus": "Change status",
    "newStatus": "New status",
    "waitingFor": "Waiting for",
    "expectedOn": "Expected date",
    "reopen": "Reopen",
    "reopenWhy": "Why is it being reopened?",
    "rate": "Rate the work (1 to 5)",
    "comment": "Add a comment",
    "internal": "Office note: residents cannot see it",
    "internalTag": "Office note",
    "timeline": "What happened",
    "new": "New request",
    "newHint": "For someone who phoned or came to the office. The people of the flat are told about every update.",
    "forWhom": "Flat",
    "commonArea": "Common area",
    "location": "Where exactly",
    "what": "What is wrong",
    "details": "More details",
    "makeUrgent": "Urgent: do it in half the usual time",
    "save": "Save request",
    "noteSeen": "Optional. Residents can see this note."
  },
  "timeline": {
    "created": "Raised by {{by}}",
    "assigned": "{{by}} assigned it to {{worker}}",
    "status": "{{by}} marked it: {{status}}",
    "comment": "{{by}} commented",
    "reopened": "{{by}} reopened it",
    "rated": "{{by}} rated the work"
  },
  "today": {
    "requests": "Service requests",
    "queued": "New, not yet assigned",
    "inProgress": "In progress",
    "overdue": "Overdue",
    "done": "Done, not yet closed",
    "gate": "Gate",
    "entries": "Visitors today",
    "inside": "Inside now",
    "waiting": "Waiting at the gate",
    "flagged": "Entries to check today",
    "attention": "Needs attention",
    "nothing": "Nothing needs attention.",
    "overdueItem": "Request #{{number}} is overdue: {{title}}",
    "flaggedItem": "{{count}} gate entries today need checking",
    "gapItem": "{{device}} has not sent {{count}} entries from the last 7 days",
    "queuedItem": "{{count}} new requests need a worker"
  },
  "kind": {
    "guest": "Guest",
    "delivery": "Delivery",
    "cab": "Cab",
    "service": "Service",
    "daily_help": "Daily help"
  },
  "visitStatus": {
    "waiting": "Waiting",
    "approved": "Approved",
    "refused": "Refused",
    "inside": "Inside",
    "left": "Left"
  },
  "flags": {
    "recorded_offline": {
      "name": "Recorded offline",
      "why": "The gate phone had no internet, so nobody was asked in the app."
    },
    "phone_approval": {
      "name": "Approved by phone",
      "why": "The guard phoned the resident and recorded the answer."
    },
    "pin_not_verified": {
      "name": "PIN not checked",
      "why": "The guard's shift started without a PIN check."
    },
    "disputed": {
      "name": "Resident disputes it",
      "why": "A resident says this was not their visitor."
    },
    "still_inside": {
      "name": "Still inside",
      "why": "Entered long ago and no exit was recorded."
    },
    "late_upload": {
      "name": "Uploaded late",
      "why": "It reached the server long after it was recorded."
    },
    "pass_problem": {
      "name": "Pass problem",
      "why": "The guest pass or daily help was no longer valid when the guard let them in."
    },
    "corrected": {
      "name": "Corrected",
      "why": "The office added a correction. The original is still shown."
    }
  },
  "decision": {
    "pending": "No answer yet",
    "approved": "Approved",
    "refused": "Refused",
    "no_response": "Did not answer"
  },
  "via": {
    "app": "in the app",
    "phone_call": "by phone",
    "pass": "with a pass",
    "daily_help": "as daily help"
  },
  "check": {
    "confirmed": "Resident confirmed",
    "disputed": "Resident disputes it"
  },
  "event": {
    "arrived": "Arrived",
    "approved": "Approved",
    "refused": "Refused",
    "no_response": "No answer",
    "entered": "Entered",
    "left": "Left",
    "corrected": "Corrected",
    "confirmed": "Resident confirmed",
    "disputed": "Resident disputed",
    "purged": "Personal details removed"
  },
  "field": {
    "visitor_name": "Visitor name",
    "visitor_phone": "Visitor phone",
    "vehicle_number": "Vehicle number",
    "company": "Company",
    "party_size": "Number of people",
    "left_at": "Time left"
  },
  "gate": {
    "type": "Type",
    "visitor": "Visitor",
    "arrived": "Arrived",
    "entered": "Entered",
    "left": "Left",
    "guard": "Guard",
    "gate": "Gate",
    "received": "Reached server",
    "flaggedOnly": "Only entries to check",
    "search": "Visitor, vehicle or company",
    "empty": "No entries match.",
    "noName": "Name not given",
    "removed": "Personal details were removed after the retention period.",
    "people": "{{count}} people",
    "export": "Download CSV",
    "exportTitle": "Download the register",
    "exportHint": "Up to 92 days at a time.",
    "badRange": "Choose an end date on or after the start, at most 92 days.",
    "gaps": "Missing entries",
    "gapsHint": "Each gate phone numbers its entries. These numbers are missing from the register in the last 7 days.",
    "gapItem": "{{device}}: numbers {{first}} to {{last}}, before {{until}}",
    "noGaps": "No missing entries in the last 7 days.",
    "answers": "Flats and answers",
    "history": "Recorded events",
    "eventNumber": "Phone entry {{number}}",
    "corrections": "Corrections",
    "addCorrection": "Add a correction",
    "correctionHint": "The original stays visible next to the correction.",
    "field": "What to correct",
    "newValue": "Correct value",
    "reason": "Reason"
  },
  "flats": {
    "addBlock": "Add block",
    "addFlat": "Add flat",
    "order": "Order in lists",
    "number": "Flat number",
    "floor": "Floor",
    "area": "Area (sq ft)",
    "type": "Flat type",
    "inUse": "Flat is in use",
    "search": "Flat or resident name",
    "residents": "Residents",
    "nobody": "Nobody added",
    "empty": "No flats yet. Add one, or import the sheet.",
    "needBlock": "Add a block first.",
    "people": "People",
    "addPerson": "Add person",
    "relation": "Relation",
    "livesHere": "Lives here",
    "approves": "Approves visitors",
    "startsOn": "Moved in on",
    "endStay": "End stay",
    "endsOn": "Last day",
    "endBody": "{{name}} loses access to this flat. This cannot be undone.",
    "vehicles": "Vehicles",
    "addVehicle": "Add vehicle",
    "vehicleNumber": "Vehicle number",
    "noVehicles": "No vehicles added.",
    "removeVehicle": "Remove vehicle {{number}}?"
  },
  "relation": {
    "owner": "Owner",
    "tenant": "Tenant",
    "family": "Family"
  },
  "personStatus": {
    "invited": "Invited, not logged in yet",
    "active": "Active",
    "ended": "Moved out",
    "removed": "Removed"
  },
  "vehicle": {
    "two_wheeler": "Two-wheeler",
    "car": "Car",
    "other": "Other"
  },
  "import": {
    "intro": "Download the template, fill one row per flat, then upload it. Nothing is saved until you confirm.",
    "template": "Download template",
    "file": "Excel file (.xlsx, up to 2 MB)",
    "upload": "Check the sheet",
    "problems": "Problems to fix: {{count}}. Fix them in Excel and upload again.",
    "row": "Row",
    "column": "Column",
    "problem": "Problem",
    "ready": "No problems. New blocks: {{blocks}}. New flats: {{flats}}. People to invite: {{people}}.",
    "confirm": "Confirm import",
    "done": "Imported. Blocks added: {{blocks}}. Flats added: {{flats}}. People invited: {{people}}.",
    "owner": "Owner",
    "tenant": "Tenant",
    "preview": "Rows in the sheet"
  },
  "staff": {
    "add": "Add staff",
    "role": "Role",
    "pin": "Gate PIN (6 digits)",
    "setPin": "Set PIN",
    "pinSet": "PIN saved for {{name}}.",
    "skills": "Work types",
    "removeBody": "{{name}} loses this role at once.",
    "openJobs": "{{count}} open jobs",
    "empty": "No staff added yet."
  },
  "role": {
    "admin": "Admin",
    "manager": "Manager",
    "treasurer": "Treasurer",
    "secretary": "Block secretary",
    "worker": "Worker",
    "guard": "Guard"
  },
  "help": {
    "add": "Add daily help",
    "work": "Work (maid, driver, cook…)",
    "flats": "Flats they work for",
    "findFlat": "Find a flat",
    "selected": "{{count}} selected",
    "code": "Gate code",
    "inside": "Inside since {{at}}",
    "stop": "Stop",
    "resume": "Start again",
    "empty": "No daily help added yet."
  },
  "devices": {
    "gates": "Gates",
    "addGate": "Add gate",
    "add": "Add gate phone",
    "label": "Name for this phone",
    "scan": "On the gate phone, open the Maneeo Colony app and scan this code. It works once, until {{at}}.",
    "qr": "QR code to set up the gate phone",
    "state": {
      "waiting": "Waiting for the phone to scan",
      "active": "Working",
      "revoked": "Access removed"
    },
    "lastSeen": "Last seen {{at}}",
    "never": "Never connected",
    "revoke": "Remove access",
    "revokeBody": "{{name}} stops working at once. Entries it has not uploaded will be lost.",
    "empty": "No gate phones yet."
  },
  "settings": {
    "society": "Property details",
    "address": "Address",
    "city": "City",
    "state": "State",
    "pincode": "PIN code",
    "response": "Seconds a resident has to answer a visitor",
    "photo": "Guard must take a visitor photo",
    "retention": "Days to keep visitor details (7 to 365)",
    "autoClose": "Days before a done request closes",
    "categories": "Request categories",
    "hours": "Target hours",
    "addCategory": "Add category"
  },
  "builder": {
    "add": "Add property",
    "members": "People with access",
    "empty": "No properties yet.",
    "open": "Open",
    "viewOnly": "You can see the list only.",
    "addMember": "Add person",
    "removeBody": "{{phone}} loses access to all of this builder's properties."
  },
  "orgRole": {
    "owner": "Owner: manages properties and people",
    "viewer": "Viewer: sees the list"
  }
};
