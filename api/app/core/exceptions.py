"""
Custom exceptions for the application.
"""


class TalivoException(Exception):
    """Base exception for all Talivo application exceptions."""
    pass


class ValidationError(TalivoException):
    """Raised when validation fails."""
    pass


class NotFoundError(TalivoException):
    """Raised when a requested resource is not found."""
    pass


class ConflictError(TalivoException):
    """Raised when there's a conflict (e.g., duplicate entry)."""
    pass


class AuthenticationError(TalivoException):
    """Raised when authentication fails."""
    pass


class AuthorizationError(TalivoException):
    """Raised when authorization fails."""
    pass


class InfrastructureError(TalivoException):
    """Raised when infrastructure or upstream services fail."""
    pass

