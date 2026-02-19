# Apple Developer: Bundle ID, App ID, and Sign in with Apple

Step-by-step guide to choose a bundle ID, create an App ID in Apple Developer, and enable Sign in with Apple for Talivo.

**This project uses the bundle ID `ai.learnfromdata.talivo`** (same as Android’s `applicationId`). Use that ID in Apple Developer, Xcode, and Google Cloud (iOS OAuth client).

## Prerequisites

- **Apple Developer Program membership** ($99/year). Enroll at [developer.apple.com/programs](https://developer.apple.com/programs/) if you have not already.
- **Apple ID** used for the developer account (same one you use in Xcode for signing).

---

## 1. Choose your Bundle ID

### What it is

The **Bundle ID** (e.g. `ai.learnfromdata.talivo`) is a unique identifier for your app. Apple uses it to link your app in Xcode to the app record in App Store Connect and to capabilities (e.g. Sign in with Apple).

### Rules

- **Reverse-DNS style**: `com.yourcompany.appname` or `com.yourdomain.talivo`.
- **Unique**: No other app in the App Store can use the same bundle ID.
- **Permanent**: Changing it later is effectively a new app (new listing, no update path from the old ID).

### Good patterns

- `com.talivo.app` — if you own the domain or brand “Talivo”.
- `com.yourcompany.talivo` — if “yourcompany” is your company or product name.
- `com.yourdomain.talivo` — if “yourdomain” is your actual domain (e.g. `com.johndoe.talivo`).

### What to avoid

- `com.example.*` — reserved for samples; App Store will reject or you cannot use it for production.
- Generic names that might conflict (e.g. `com.app.talivo`).

**Decision**: This repo uses **`ai.learnfromdata.talivo`** so iOS matches Android. Use it everywhere (Apple Developer, Xcode, App Store Connect, and in Google Cloud for the iOS OAuth client). The steps below refer to this bundle ID.

---

## 2. Create the App ID in Apple Developer

1. **Open Identifiers**
   - Go to [Apple Developer → Account](https://developer.apple.com/account).
   - Sign in with your Apple ID.
   - In the sidebar: **Certificates, Identifiers & Profiles** → **Identifiers**.

2. **Start new App ID**
   - Click the **+** button (or “Register an identifier”).
   - Select **App IDs** → **Continue**.

3. **Select type**
   - Choose **App** (not App Clip) → **Continue**.

4. **Description and Bundle ID**
   - **Description**: e.g. `Talivo` or `Talivo iOS App` (only for your reference in the portal).
   - **Bundle ID**: choose **Explicit** and enter **`ai.learnfromdata.talivo`** (must match Xcode).
   - **Continue**.

5. **Capabilities**
   - You will see a list of capabilities (Push Notifications, Sign in with Apple, etc.).
   - **Enable “Sign in with Apple”**:
     - Find **Sign in with Apple**.
     - Check the box to enable it.
     - Leave the default “Enable as a primary App ID” (no group).
   - Enable any other capabilities you know you need (e.g. Push Notifications if you add them later). For Talivo, **Sign in with Apple** is the critical one.
   - **Continue**.

6. **Review and register**
   - Review the summary (description, bundle ID, capabilities).
   - Click **Register**.

Your App ID is now created with Sign in with Apple enabled.

---

## 3. Enable Sign in with Apple (verification)

If you enabled it in step 2, you are done. To double-check or enable it later:

1. In **Identifiers**, click your App ID (`ai.learnfromdata.talivo`).
2. In the **Capabilities** list, find **Sign in with Apple**.
3. Ensure it is **checked**.
4. If you change it, click **Save**.

No extra configuration is required for the default “Sign in with Apple” (no federation with your own backend at this stage). The app will use Apple’s standard Sign in with Apple flow.

---

## 4. Use the same Bundle ID in Xcode / Flutter

After the App ID exists in the Developer portal:

1. **Update the Flutter/iOS project** to use the same bundle ID (`ai.learnfromdata.talivo`) in:
   - `app/ios/Runner.xcodeproj/project.pbxproj` (Runner and RunnerTests targets).
2. **Open the iOS project in Xcode** (e.g. `app/ios/Runner.xcworkspace`).
3. Select the **Runner** target → **Signing & Capabilities**.
4. Confirm **Team** is your Apple Developer team and **Bundle Identifier** is `ai.learnfromdata.talivo`.
5. In **Signing & Capabilities**, click **+ Capability** and add **Sign in with Apple** if it is not already there. Xcode will sync this with the App ID; the entitlement file (`Runner.entitlements`) should then contain the Sign in with Apple entitlement.

Once the bundle ID and capability match the portal, archiving and uploading to App Store Connect will work with the correct App ID and Sign in with Apple.

---

## 5. Quick reference

| Step | Where | Action |
|------|--------|--------|
| 1 | Your decision | Use bundle ID `ai.learnfromdata.talivo` (matches Android). |
| 2 | developer.apple.com → Identifiers → + | Create App ID, explicit bundle ID, enable Sign in with Apple. |
| 3 | Identifiers → your App ID | Verify Sign in with Apple is enabled. |
| 4 | Xcode / project.pbxproj | Set same bundle ID; add Sign in with Apple capability. |

---

## Troubleshooting

- **“Failed to register bundle ID”**  
  The ID may already be taken or you may have used a restricted prefix. Try another (e.g. include your name or domain).

- **Sign in with Apple not in the list**  
  Ensure you are under **App IDs** (not Mac or other type) and that the identifier type is **App**.

- **Xcode: “Sign in with Apple” capability missing or fails**  
  Confirm the same bundle ID is used in the Developer portal and in Xcode. Re-download provisioning profiles if needed (Xcode → Settings → Accounts → [Your Apple ID] → Download Manual Profiles).

- **Provisioning profile errors**  
  Let Xcode manage signing (“Automatically manage signing”) and ensure the correct team is selected; Xcode will create or update profiles for the bundle ID and capabilities.
