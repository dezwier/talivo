# Apple App Store subscription setup

This guide covers the App Store Connect and Apple-side setup needed before iOS subscriptions can work in the app.

## 1) Create the subscription product

In App Store Connect:

1. Open your app.
2. Go to `Subscriptions`.
3. Create a subscription group (for example: `Premium`).
4. Create a product with id `premium_monthly`.
5. Add localization, price, and availability.
6. Mark the subscription as ready for submission.

The Flutter client uses `premium_monthly` as the store product id, so keep that id aligned.

## 2) Ensure paid agreements are active

In App Store Connect:

- Complete Paid Applications agreement.
- Complete banking and tax forms.

Without this, purchases will not complete in sandbox/production.

## 3) Create sandbox test users

In App Store Connect:

1. Go to `Users and Access` -> `Sandbox` -> `Testers`.
2. Create at least one sandbox Apple ID.
3. On test device, sign out of production media account if needed and use sandbox flow during purchase prompt.

## 4) Configure backend credentials for receipt verification

This project verifies Apple subscriptions server-side using App Store receipt validation.

Set these API environment variables:

- `APPLE_SHARED_SECRET`: App-specific shared secret from App Store Connect (Subscriptions settings).
- `APPLE_BUNDLE_ID`: iOS bundle id (for example `ai.learnfromdata.talivo`).

Optional but recommended:

- Keep `APPLE_CLIENT_ID` set for Sign in with Apple auth verification (already used by auth flow).

## 5) Build and test through TestFlight/internal distribution

Recommended validation flow:

1. Install an iOS build with in-app purchases enabled.
2. Sign in with a non-premium account.
3. Open account settings -> subscribe -> premium drawer.
4. Complete sandbox purchase.
5. Confirm backend marks user as subscriber (`is_subscriber = true`).

## Quick checklist

- [ ] `premium_monthly` exists in App Store Connect and is active
- [ ] Subscription group configured
- [ ] Paid agreement, tax, and banking completed
- [ ] Sandbox tester account created
- [ ] `APPLE_SHARED_SECRET` configured in API runtime
- [ ] `APPLE_BUNDLE_ID` configured in API runtime
- [ ] iOS sandbox purchase upgrades user to premium
