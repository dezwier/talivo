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
3. Click **Create subscription** (repeat so you have two products).
4. Fill in:
   - **Product ID** – `talivo_premium_monthly` or `talivo_premium_yearly`. These IDs are permanent and must match the Flutter constants.
   - **Name** and **Description** – Shown in the Play checkout.
   - **Price** – euro list price **€4.99** / month and **€39.99** / year.
5. Save and activate **both** subscriptions.

Create **two subscription products** with those ids (not one subscription with two base plans). The Flutter client queries `talivo_premium_monthly` and `talivo_premium_yearly` the same way as iOS. Putting both in Play as separate products avoids Android offer-token purchase params.

You can add more later (for example a family plan). For a single Premium tier, monthly + yearly is enough.

### Free trial (yearly)

1. Open `talivo_premium_yearly` → its base plan → **Add offer**.
2. Eligibility **New customer acquisition**, *never had any subscription in this app*. Add one phase: **Free trial**, 7 days. Activate.

The app reads the offer from Play: the Premium drawer shows "Try 7 days free" with the price it renews at, and buys that offer. No app release is needed to change or end it.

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

**Body:** `{ "store": "google_play", "purchase_token": "...", "product_id": "talivo_premium_monthly" }`  
(`product_id` is the Play product id: `talivo_premium_monthly` or `talivo_premium_yearly`. Both unlock the same Premium entitlement.)

The backend:

1. **Verifies the token** with the Google Play Developer API (`purchases.subscriptionsv2.get`) using the service account.
2. Reads **real expiry** and **subscription state** (active, in_grace_period, canceled, expired) from Google’s response.
3. Inserts or updates a row in the `subscription` table with that expiry and status.
4. Returns 200 and the updated user (so the app can refresh `is_subscriber`).

If verification fails (invalid/expired token, wrong package, or API error), the backend returns **400** with a clear message and does **not** create or update a subscription. Premium logic already reads from the `subscription` table; no further changes needed.

---

## Step 7: Add in-app billing to the Flutter app (implemented)

The app uses **`in_app_purchase`**. After login it starts a lifetime purchase listener. The Premium drawer lets the user pick monthly or yearly, then starts the Play billing sheet. Product ids are **`talivo_premium_monthly`** and **`talivo_premium_yearly`** in `app/lib/src/features/membership/data/subscription_purchase_service.dart`.

On `purchased` / `restored` the app:

1. Sends the purchase token to **POST /api/v1/auth/subscription**.
2. Calls **`completePurchase`** only after HTTP 200 (this acknowledges the Play purchase; without it Google may refund).
3. Refreshes `isSubscriber` from the response.

**Restore purchases** replays existing Play subscriptions for the signed-in store account.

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
- [ ] Subscription products `talivo_premium_monthly` (€4.99) and `talivo_premium_yearly` (€39.99) created and active  
- [ ] Offer on yearly: 7 days free trial, new customers
- [ ] License testers added  
- [ ] Google Play Android Developer API enabled, service account created and JSON key stored  
- [ ] Service account granted access in Play Console (API access)  
- [ ] Backend: set `GOOGLE_PLAY_CREDENTIALS_JSON` and `GOOGLE_PLAY_PACKAGE_NAME`; POST /auth/subscription verifies with Google and stores real expiry  
- [ ] Flutter: billing + purchase/restore + completePurchase after backend 200 (implemented)  
- [ ] Test with license tester account  
- [ ] When ready: upload build to Internal testing, then to Production (or testing track) when you’re ready to release
