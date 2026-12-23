# Apple App Store subscription setup

This guide covers the App Store Connect and Apple-side setup needed before iOS subscriptions can work in the app.

## 1) Create the subscription products

In App Store Connect:

1. Open your app.
2. Go to `Subscriptions`.
3. Create **one** subscription group (for example: `Premium`) so monthly and yearly are upgrades/downgrades, not stacked subs.
4. Create two auto-renewing products in that group:
   - id `talivo_premium_monthly` — 1 month, euro list price **€4.99**
   - id `talivo_premium_yearly` — 1 year, euro list price **€39.99**
5. Add localization, availability, and review screenshot/notes.
6. Mark both as ready for submission. First IAP ships **with** a new app binary.

The Flutter client queries both ids (`kPremiumMonthlyProductId` / `kPremiumYearlyProductId` in `app/lib/src/features/membership/data/subscription_purchase_service.dart`). Keep the store ids aligned.

### Free trial (yearly)

1. Open `talivo_premium_yearly` → Subscription Prices → **+** → **Create Introductory Offer**.
2. All countries, a start date and no end date, type **Free**, duration **1 week**.

The app reads the offer from the store: the Premium drawer shows "Try 7 days free" and what comes after it only to who can still have it (one introductory offer per subscription group and Apple ID). No app release is needed to add, change or end the offer. Apple applies it to the purchase by itself.

## 2) Ensure paid agreements are active

In App Store Connect:

- Complete Paid Applications agreement.
- Complete banking and tax forms.

Without this, purchases will not complete in sandbox/production.

## 3) Create sandbox test users

In App Store Connect:

1. Go to `Users and Access` -> `Sandbox` -> `Testers`.
2. Create at least one sandbox Apple ID.
3. On the test device, use **Settings → App Store → Sandbox Account** (or the purchase prompt) with that tester. Do not use your production Apple ID.

## 4) Configure backend credentials

The API verifies StoreKit 2 **JWS** locally (Apple Root CA - G3) and still accepts classic **verifyReceipt** payloads.

Set these API environment variables on Railway (FastAPI):

- `APPLE_BUNDLE_ID`: iOS bundle id (`ai.learnfromdata.talivo`).
- `APPLE_SHARED_SECRET`: App-specific shared secret from App Store Connect (needed only for verifyReceipt fallback).

Optional but recommended:


## 5) What the app does

1. Lifetime `purchaseStream` listener (started after login) registers `purchased` / `restored` transactions with `POST /api/v1/auth/subscription` (`store: app_store`).
2. `completePurchase` runs only after a successful backend response.
3. Paywall shows store-localized monthly/yearly prices, Restore purchases, Privacy Policy, Terms of Use, and auto-renew copy.
4. On launch (signed-in user), the app calls restore so renewals can refresh `expires_at_utc`.

## 6) Build and test through TestFlight

1. Install an iOS build that includes this IAP code.
2. Sign in with a non-premium Talivo account.
3. Open Profile → Account → Premium.
4. Complete a sandbox purchase for monthly or yearly.
5. Confirm the API marks the user as subscriber (`is_subscriber = true`).
6. Reinstall / Restore purchases and confirm Premium returns.

## Quick checklist

- [ ] `talivo_premium_monthly` and `talivo_premium_yearly` exist in the same subscription group
- [ ] Euro prices €4.99 / €39.99 (other storefronts are converted by Apple)
- [ ] Introductory offer on yearly: free, 1 week
- [ ] Paid agreement, tax, and banking completed
- [ ] Sandbox tester account created
- [ ] `APPLE_BUNDLE_ID` configured in API runtime
- [ ] `APPLE_SHARED_SECRET` configured for receipt fallback
- [ ] TestFlight sandbox purchase upgrades the user to premium
- [ ] Restore purchases works
