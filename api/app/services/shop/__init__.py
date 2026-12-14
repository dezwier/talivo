"""The card shop on learnfromdata.ai/talivo (models: app/models/shop.py).

- ``catalog``: the sets as the page sees them, checkout, the waitlist;
- ``webhook``: Stripe's events (paid, expired);
- ``admin``: the admin's Shop page;
- ``stripe_api``, ``emails``: Stripe over HTTPS, and the order mails.
"""
