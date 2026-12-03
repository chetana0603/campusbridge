CampusBridge summary card + REST endpoint

Deploy (from this folder, in the VS Code terminal):
    sf project deploy start --source-dir force-app --target-org campusbridge

Then in the org: open any Student (Contact) record > gear icon > Edit Page > drag "CampusBridge Student Summary" onto the page > Save > Activate.
REST test (after deploy):  /services/apexrest/campusbridge/student/<PRN>
