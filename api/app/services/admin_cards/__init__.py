"""The admin's Cards tab: one filter set over three levels.

- concept: one per meaning, across languages (its image);
- lemma: one per concept and language (its text, made by a text model);
- card: one per lemma and explanation language (its grammar breakdown).

``filters`` turns the sidebar into SQL, ``levels`` counts each level for the charts,
``candidates`` lists what a generate button would make, ``tables`` pages the rows. The
generate buttons run the nightly prefill jobs on those candidates
(``admin_cron_run_service``).
"""
