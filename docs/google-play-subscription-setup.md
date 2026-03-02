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

When a user buys on the device, Google gives you a **purchase token**. Your app sends that (with the user’s auth) to your backend; the backend calls Google’s API to verify the token and then stores the subscription. After that, your existing logic (derived from the `subscription` table) already gives them premium.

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

Now your backend can use this JSON key to call Google’s API and verify purchase tokens.

---

## Step 6: Add an endpoint on your backend to register a subscription

The app will send: “User X bought subscription; here is the purchase token and product ID.”

The backend should:

1. Verify the token with the Google Play Developer API (using the service account).
2. Insert or update a row in your `subscription` table (`store='google_play'`, `store_subscription_id` = purchase token, `product_id` = your internal id, e.g. `premium`, `status` and `expires_at_utc` from Google’s response).
3. Return success (and optionally the updated user so the app can refresh `is_subscriber`).

So you need something like:

- **POST /auth/me/subscription** or **POST /me/subscription**  
  Body: `{ "store": "google_play", "purchase_token": "...", "product_id": "premium_monthly" }`  
  (or similar; product_id can be your internal `premium`.)

Implementation steps:

- In the API, add a route (e.g. under `auth` or `users`) that:
  - Requires the user to be authenticated (same as your other “me” endpoints).
  - Reads `store`, `purchase_token`, and optionally `product_id` from the body.
  - Calls a small **Google Play verification** helper that uses the service account to call the Play API (e.g. `purchases.subscriptions.get` or `v2` equivalent) and returns subscription state and expiry.
  - Maps Google’s product ID to your internal `product_id` (e.g. `premium`).
  - Upserts into `subscription` (by `user_id` and `store`), then returns 200 (and optionally the updated user).

You do **not** need to change your existing premium logic: it already reads from the `subscription` table.

---

## Step 7: Add in-app billing to the Flutter app

1. In `pubspec.yaml`, add a dependency for Play Billing, e.g. **`in_app_purchase`** (official Flutter plugin) or **`purchases_flutter`** (RevenueCat). For a first implementation, **`in_app_purchase`** is enough.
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
- [ ] Backend: endpoint to accept purchase token and verify with Google, then upsert `subscription`  
- [ ] Flutter: add billing dependency, purchase flow, send token to backend, refresh user  
- [ ] Test with license tester account  
- [ ] When ready: upload build to Internal testing, then to Production (or testing track) when you’re ready to release  

If you tell me which step you’re on (e.g. “I’m at Step 3” or “I want to implement the backend endpoint”), I can give you the exact clicks or code next (e.g. backend endpoint + Google verification call, or Flutter purchase flow).
