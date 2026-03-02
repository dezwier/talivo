# Google Play subscription setup – step-by-step

You’re new to this, so we go in order: first what “Upload a new APK” is for, then how subscriptions fit in, then each step to get subscriptions working.

---

## What is “Upload a new APK”?

In Google Play Console, **“Upload a new APK”** (or “Upload a new App Bundle”) is for **publishing a new version of your app** to the Play Store. It is **not** the place where you configure subscriptions.

- You use it when you’re ready to release (or update) the app that users can install.
- Subscriptions are configured separately (products, then code that uses them).

So: **don’t worry about uploading an APK until** you’ve set up subscription products and (optionally) tested with an internal test track. We’ll come back to “when to upload” at the end.

---

## Big picture: what we’re building

1. **Google Play Console** – Create subscription products (e.g. “Premium monthly”).
2. **Your backend** – Already has a `subscription` table; we’ll add an endpoint so the app can send the purchase token and you verify it with Google and save the subscription.
3. **Your Flutter app** – Add the Play Billing library, let the user buy a subscription, then send the purchase token to your backend.

When a user buys on the device, Google gives you a **purchase token**. Your app sends that (with the user’s auth) to your backend; the backend **verifies the token with the Google Play Developer API** (server-side), then stores the subscription with **real expiry and status** from Google. After that, your existing logic (derived from the `subscription` table) already gives them premium. No “placeholder” expiry is used—expiry comes from Google.

---

## Step 1: Have an app in Google Play Console

You need **one app** in Play Console (one “application” / package name).

- If you already created an app (e.g. when you first set up the project), you’re good. You’ll see it in the console dashboard.
- If not: in Play Console, use **“Create app”** and fill in name, default language, and whether it’s free/paid. Choose **Free** and you can still sell in-app subscriptions.

You do **not** need to have uploaded an APK yet to configure subscriptions. You can create products first.

---

## Step 2: Accept financial and merchant agreements

Before any paid features (including subscriptions):

1. In Play Console, open **Settings** (gear icon) → **Payments profile**.
2. Complete **Merchant registration** and any **Developer account agreements**.
3. Make sure the **Distribute on Google Play** and **Paid apps and in-app purchases** (or similar) agreements are accepted.

Without this, you won’t be able to create subscription products.

---

## Step 3: Create subscription products

1. In Play Console, open your app.
2. Go to **Monetize** → **Subscriptions** (or **Products** → **Subscriptions**).
3. Click **Create subscription**.
4. Fill in:
   - **Product ID** – e.g. `premium_monthly`. This is a permanent ID; you’ll use it in code. (Our backend uses an internal `product_id` like `premium`; you can map Play’s `premium_monthly` to that.)
   - **Name** and **Description** – Shown in the Play checkout.
   - **Price** – Set the price (or use a default and adjust in the pricing table).
5. Save and activate the subscription.

You can create more than one (e.g. `premium_monthly` and `premium_yearly`). For a single “premium” tier, one product is enough.

**Optional:** Create a **base plan** (e.g. monthly recurrence). Google’s UI will guide you; for a simple monthly subscription, one base plan is fine.

---

## Step 4: Link a license-test Gmail account (for testing)

Until the app is published, only **license testers** can make real-looking test purchases (no money is charged).

1. Play Console → **Settings** → **License testing**.
2. Add the Gmail address of your test account.
3. (Optional) Add more testers.

Use this account on a device or emulator when testing “buy subscription” in your app.

---

## Step 5: Get backend credentials to call Google’s API

Your backend will verify purchase tokens with the **Google Play Developer API**. For that it needs a **service account** that has access to your Play app.

1. **Google Cloud Console** – Go to [console.cloud.google.com](https://console.cloud.google.com).
2. Create or select a project (can be the same as for Firebase, or a new one).
3. **APIs & Services** → **Library** → search for **Google Play Android Developer API** → **Enable** it.
4. **APIs & Services** → **Credentials** → **Create credentials** → **Service account**.
   - Name it (e.g. “Play subscription verification”).
   - Create and download the **JSON key**. Store it securely (e.g. in env or secret manager); the backend will use it to get access tokens.
5. **Link the service account to Play Console:**
   - Play Console → **Settings** → **API access**.
   - Link the Cloud project if needed, then find the service account and **Grant access**.
   - Under **Permissions**, give it at least **View financial data** and **View app information** (needed to verify subscriptions). Save.

**Backend environment variables (required for server-side verification):**

- **`GOOGLE_PLAY_CREDENTIALS_JSON`** – The full contents of the service account JSON key file, as a single string. (Alternatively, the path to the JSON file on the server; the backend will read it.)
- **`GOOGLE_PLAY_PACKAGE_NAME`** – Your Android app’s package name (e.g. `ai.learnfromdata.talivo`). Must match the app that sells the subscription.

**Where does the JSON come from?**  
When you create the service account (step 4 above), Google Cloud lets you **Create key** → **JSON** → **Create**. That downloads a file like `your-project-12345-abcdef.json`. The **contents** of that file (the whole JSON object) is what you put in `GOOGLE_PLAY_CREDENTIALS_JSON`.

**Where do I set these variables?**

- **Railway:** Open your project → select the **API** service (the one that runs the FastAPI app) → **Variables** (or **Settings** → **Variables**). Add a variable named `GOOGLE_PLAY_CREDENTIALS_JSON` and paste the **entire** JSON file content as the value (one long line is fine). For the key, use a **Raw** variable or a **Secret** so the JSON isn’t shown in logs. Add `GOOGLE_PLAY_PACKAGE_NAME` = `ai.learnfromdata.talivo` (or your app’s package name).
- **Local dev:** In the `api` folder, create or edit `.env` and add:
  - `GOOGLE_PLAY_CREDENTIALS_JSON={"type":"service_account",...}` (paste the full JSON on one line, or use a path like `/path/to/your-key.json`),
  - `GOOGLE_PLAY_PACKAGE_NAME=ai.learnfromdata.talivo`.

Without these, **POST /auth/subscription** for `store=google_play` will return 400 with a message that verification is not configured. The backend does **not** accept unverified tokens or use a placeholder expiry.

---

## Step 6: Backend endpoint to register a subscription (implemented)

The app sends: “User X bought subscription; here is the purchase token and product ID.”

**Endpoint:** **POST /api/v1/auth/subscription** (authenticated with your app JWT).

**Body:** `{ "store": "google_play", "purchase_token": "...", "product_id": "premium" }`  
(`product_id` is your internal id, e.g. `premium`; the app can send the Play product ID like `premium_monthly` and the backend accepts it.)

The backend:

1. **Verifies the token** with the Google Play Developer API (`purchases.subscriptionsv2.get`) using the service account.
2. Reads **real expiry** and **subscription state** (active, in_grace_period, canceled, expired) from Google’s response.
3. Inserts or updates a row in the `subscription` table with that expiry and status.
4. Returns 200 and the updated user (so the app can refresh `is_subscriber`).

If verification fails (invalid/expired token, wrong package, or API error), the backend returns **400** with a clear message and does **not** create or update a subscription. Premium logic already reads from the `subscription` table; no further changes needed.

---

## Step 7: Add in-app billing to the Flutter app (implemented)

The app uses **`in_app_purchase`** and the membership "Become a member" button starts the purchase flow. The subscription product ID is set in `app/lib/src/features/membership/data/subscription_purchase_service.dart` as **`kPremiumSubscriptionProductId`** (default: `premium_monthly`). If your product in Play Console has a different ID, change that constant.

1. ~~In `pubspec.yaml`, add a dependency~~ Done: `in_app_purchase` is already added.
2. In the app:
   - **Initialize** the in-app purchase plugin (e.g. when the app starts, after login if needed).
   - **Load products** – request product details for your subscription product ID(s) (e.g. `premium_monthly`).
   - **Purchase flow** – when the user taps “Subscribe”, call the plugin’s purchase method with the product ID. The plugin opens the Play billing UI.
   - **Listen for purchase updates** – when a purchase completes (or is pending), get the **purchase token** (and product ID) from the purchase object.
   - **Send to backend** – call your new endpoint (e.g. `POST /me/subscription`) with the purchase token and product ID, plus the user’s auth token.
   - **Refresh user state** – after a successful response, refresh the current user (or set `isSubscriber` from the response) so the UI shows premium immediately.

Use the **license tester** account on the device so the purchase doesn’t charge real money.

---

## Step 8: When to upload an APK/App Bundle

- **Internal testing:** You can upload a build to the **Internal testing** track and install it via the Play Console link. No review needed. Use this to test subscriptions with your license testers.
- **Production:** When you’re ready for real users, upload to **Production** (or **Closed/Open testing** first). “Upload a new APK” (or App Bundle) is used for that.

So the order is:

1. Configure subscriptions (products, pricing) in Play Console.  
2. Implement backend endpoint and Flutter billing + call to backend.  
3. Test with an internal build and license testers.  
4. When everything works, upload a new APK/App Bundle for the track you want (internal → testing → production).

---

## Quick checklist

- [ ] App exists in Play Console  
- [ ] Payments profile and agreements accepted  
- [ ] Subscription product(s) created and active  
- [ ] License testers added  
- [ ] Google Play Android Developer API enabled, service account created and JSON key stored  
- [ ] Service account granted access in Play Console (API access)  
- [ ] Backend: set `GOOGLE_PLAY_CREDENTIALS_JSON` and `GOOGLE_PLAY_PACKAGE_NAME`; POST /auth/subscription verifies with Google and stores real expiry  
- [ ] Flutter: billing + purchase flow + send token to backend + refresh user (implemented)  
- [ ] Test with license tester account  
- [ ] When ready: upload build to Internal testing, then to Production (or testing track) when you’re ready to release  

If you tell me which step you’re on (e.g. “I’m at Step 3” or “I want to implement the backend endpoint”), I can give you the exact clicks or code next (e.g. backend endpoint + Google verification call, or Flutter purchase flow).
