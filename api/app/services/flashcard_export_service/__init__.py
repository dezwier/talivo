"""Flashcard exports as background jobs (see docs/flashcard-export.md).

``exports``: the API side (ask, list, download, delete); ``worker``: printing on the worker
service and the hourly sweep; ``files``: where the PDFs live (the media bucket).
"""
