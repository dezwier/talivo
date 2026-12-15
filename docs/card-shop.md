# Card shop

Printed Talivo card sets, sold on [learnfromdata.ai/talivo](https://learnfromdata.ai/talivo/#shop) and paid through Stripe Checkout. The page and the admin live in learnfromdata (`website/src/components/talivo/`, `private/admin/src/apps/talivo/shop/`); orders, stock and the waitlist live here.

| Where | What |
| --- | --- |
| `app/models/shop.py`, migrations `201_shop`, `202_shop_order_items` | `shop_product` (one set: a pack of the app and a language pair, price, shipping, stock, open), `shop_order` (one Stripe Checkout), `shop_order_item` (its sets, how many of each), `shop_waitlist` |
| `app/services/shop/` | `catalog` (what can be bought, checkout, waitlist), `webhook` (Stripe's events), `admin`, `emails`, `stripe_api` (Stripe over HTTPS, no SDK) |
| `GET /api/v1/shop` | the sets and how many can be bought now (0 = sold out) |
| `GET /api/v1/shop/packs` | the app's packs (public `A1.1 Vocab`, `A1.2 Vocab`, ... with cards), for the page's pack picker |
| `POST /api/v1/shop/checkout` `{items: [{sku, quantity}]}` | `{url}` of a Stripe Checkout page, a line per set and one shipping fee; holds the sets 31 minutes |
| `POST /api/v1/shop/waitlist` `{email, wish}` | the waitlist; the page sends the language and the packs (`Italian · A1.1, A1.2`) |
| `GET /api/v1/shop/orders/{session_id}` | the thank-you page: status, no personal data |
| `POST /api/v1/shop/webhook` | Stripe, checked against `STRIPE_WEBHOOK_SECRET` |
| `/api/v1/admin/shop` | the admin's Shop page: sets, orders, waitlist |

`/api/v1/shop` needs no client key and no App Check (the website and Stripe call it).

## How it stays under control

- A set can be bought only when **Stripe is set up**, the set is **open** and it has **stock** left after the checkouts that are still open. Anything else reads "Sold out" on the page, which then offers the waitlist.
- A checkout **holds** its sets until Stripe says it is paid (stock goes down) or expired (they are free again), at most 31 minutes; a bank payment Stripe confirms later holds them up to 7 days.
- At most 5 of one set and 10 sets in all per order, 10 checkouts per hour per visitor. One set sold out stops the whole checkout.
- Close a set in the admin to pause orders at once; the page shows it sold out.

## Running it

1. **Stripe**: in the [dashboard](https://dashboard.stripe.com/apikeys), the secret key. Add a [webhook endpoint](https://dashboard.stripe.com/webhooks) at `https://archipelago-production.up.railway.app/api/v1/shop/webhook` for `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` and `checkout.session.expired`; note its signing secret. Turn on the payment methods you want (cards, Bancontact, ...) under [Payment methods](https://dashboard.stripe.com/settings/payment_methods).
2. **Railway** (`FastAPI backend`, production): `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`. Optional: `SHOP_SHIP_COUNTRIES` (default `BE,NL,LU`), `SHOP_NOTIFY_EMAIL` (new orders; default `FEEDBACK_TO_EMAIL`), `SHOP_SITE_URL` (default `https://learnfromdata.ai/talivo`). Mails go out like the feedback form's (`FEEDBACK_FROM_EMAIL` and Resend or SMTP).
3. **Admin** ([Shop](https://private.learnfromdata.ai/admin/talivo/app/shop)): add a set (level and language codes), set its stock and price, open it. Each pack (A1.1, A1.2, ...) of a language pair is a set of its own; the page offers the open ones of a pair together.
4. **Each order**: the admin lists it under To ship, oldest first, with the address. Post it, then Mark shipped (with a tracking link if you have one): the buyer gets a mail. A refund is done in Stripe; then Cancel (refunded) puts the sets back on the shelf.

Before the first sale: the seller's details in the website's shop terms (`website/src/legal/talivo/shop-terms.md`: enterprise number, VAT status).
