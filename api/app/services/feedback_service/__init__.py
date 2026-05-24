"""Feedback mail delivery service."""

from .service import FeedbackDeliveryError, FeedbackEmailMetadata, deliver_feedback_email

__all__ = [
    "FeedbackDeliveryError",
    "FeedbackEmailMetadata",
    "deliver_feedback_email",
]
