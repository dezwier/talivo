from pydantic import BaseModel, EmailStr, Field, field_validator
from typing import Optional

from app.utils.username import USERNAME_PATTERN


class LoginRequest(BaseModel):
    """Login request schema."""
    username: str = Field(..., description="Username or email")
    password: str = Field(..., min_length=1, description="Password")


class RegisterRequest(BaseModel):
    """Registration request schema."""
    username: str = Field(
        ...,
        min_length=3,
        max_length=50,
        pattern=USERNAME_PATTERN,
        description="Username",
    )
    email: EmailStr = Field(..., description="Email address")
    password: str = Field(..., min_length=6, description="Password (minimum 6 characters)")
    native_language: str = Field(..., max_length=2, description="Native language code (e.g., 'en', 'fr')")
    learning_language: Optional[str] = Field(None, max_length=2, description="Learning language code (e.g., 'en', 'fr')")
    full_name: Optional[str] = Field(None, max_length=200, description="User's full name")

    @field_validator("username")
    @classmethod
    def _reject_path_segments(cls, value: str) -> str:
        # Pattern blocks most unsafe forms; reject explicit traversal markers too.
        if ".." in value or "/" in value or "\\" in value:
            raise ValueError("Username must not contain path separators")
        return value.strip()


class UserResponse(BaseModel):
    """User response schema (without password)."""
    id: int
    username: str
    email: str
    lang_native: str
    lang_learning: Optional[str] = None
    created_at: str
    full_name: Optional[str] = None
    image_url: Optional[str] = None
    leitner_interval_start: int = 5
    daily_goal: int = 10
    is_subscriber: bool = False
    is_admin: bool = False
    timezone: Optional[str] = None  # IANA e.g. "Europe/Brussels"; for daily quota "today"
    trophy_write_count: int = 0
    trophy_learn_count: int = 0
    trophy_graduate_count: int = 0
    # Push notification preferences
    push_card_creation_enabled: bool = True
    push_cards_due_enabled: bool = True
    push_daily_reminder_enabled: bool = True
    push_trophy_enabled: bool = True
    push_sharing_enabled: bool = True
    push_friend_requests_enabled: bool = True
    daily_reminder_minutes: int = 480  # 0-1439; default 480 = 8:00

    class Config:
        from_attributes = True


class PushPreferencesResponse(BaseModel):
    """Push notification preferences (subset for GET)."""
    push_card_creation_enabled: bool = True
    push_cards_due_enabled: bool = True
    push_daily_reminder_enabled: bool = True
    push_trophy_enabled: bool = True
    push_sharing_enabled: bool = True
    push_friend_requests_enabled: bool = True
    daily_reminder_minutes: int = 480


class UpdatePushPreferencesRequest(BaseModel):
    """Update push notification preferences."""
    push_card_creation_enabled: Optional[bool] = None
    push_cards_due_enabled: Optional[bool] = None
    push_daily_reminder_enabled: Optional[bool] = None
    push_trophy_enabled: Optional[bool] = None
    push_sharing_enabled: Optional[bool] = None
    push_friend_requests_enabled: Optional[bool] = None
    daily_reminder_minutes: Optional[int] = Field(None, ge=0, le=1439, description="Minutes since midnight (0-1439); 480 = 8:00")


class RegisterDeviceTokenRequest(BaseModel):
    """Register FCM (or other) device token for push."""
    token: str = Field(..., min_length=1, description="FCM device token")
    platform: str = Field(default="android", description="android | ios | web")


class RegisterSubscriptionRequest(BaseModel):
    """Register a store subscription (e.g. after Google Play purchase)."""
    store: str = Field(..., description="google_play | app_store")
    purchase_token: str = Field(..., min_length=1, description="Purchase token (Google) or transaction ID (Apple)")
    product_id: str = Field(default="premium", max_length=64, description="Product ID from the store (e.g. premium_monthly)")


class UpdateUserLanguagesRequest(BaseModel):
    """Update user languages request schema."""
    lang_native: Optional[str] = Field(None, max_length=2, description="Native language code (e.g., 'en', 'fr')")
    lang_learning: Optional[str] = Field(None, max_length=2, description="Learning language code (e.g., 'en', 'fr')")


class UpdateLeitnerConfigRequest(BaseModel):
    """Update legacy Leitner interval-start preference."""
    leitner_interval_start: Optional[int] = Field(None, ge=1, le=24, description="Starting interval in hours (1-24)")


class UpdateDailyGoalRequest(BaseModel):
    """Update daily goal request schema."""
    daily_goal: int = Field(..., description="Daily training goal in minutes (5-60, in 5-minute increments)")


class UpdateProfileRequest(BaseModel):
    """Update user profile request schema."""
    username: Optional[str] = Field(
        None,
        min_length=3,
        max_length=50,
        pattern=USERNAME_PATTERN,
        description="Username",
    )
    email: Optional[EmailStr] = Field(None, description="Email address")
    current_password: Optional[str] = Field(None, description="Current password (required if password is provided)")
    password: Optional[str] = Field(None, min_length=6, description="New password (minimum 6 characters)")
    full_name: Optional[str] = Field(None, max_length=200, description="User's full name")
    timezone: Optional[str] = Field(None, max_length=64, description="IANA timezone (e.g. Europe/Brussels) for daily quota")

    @field_validator("username")
    @classmethod
    def _reject_path_segments(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return value
        if ".." in value or "/" in value or "\\" in value:
            raise ValueError("Username must not contain path separators")
        return value.strip()


class FirebaseLoginRequest(BaseModel):
    """Request body for Firebase Auth token exchange (email, Google, Apple)."""
    id_token: str = Field(..., description="Firebase ID token from the client")
    native_language: Optional[str] = Field(None, max_length=2, description="Native language code; used when creating a new account")
    learning_language: Optional[str] = Field(None, max_length=2, description="Learning language code; used when creating a new account")


class LinkGoogleRequest(BaseModel):
    """Request body for linking Google: either Google id_token or Firebase id_token (same as login flow)."""
    id_token: Optional[str] = Field(None, description="Google ID token (optional if firebase_id_token provided)")
    firebase_id_token: Optional[str] = Field(None, description="Firebase ID token after linking credential; avoids Google audience check")


class LinkAppleRequest(BaseModel):
    """Request body for linking Apple: Apple id_token and/or Firebase id_token after client links Apple on Firebase."""
    id_token: Optional[str] = Field(None, description="Apple identity token (if not using firebase_id_token)")
    firebase_id_token: Optional[str] = Field(
        None,
        description="Firebase ID token after linkWithCredential(Apple); required for firebase_uid users so GET linked-accounts matches Firebase",
    )
    email: Optional[str] = Field(None, description="Email (first Apple sign-in)")
    full_name: Optional[str] = Field(None, description="Full name (first Apple sign-in)")


class GoogleLoginRequest(BaseModel):
    """Request body for Google OAuth login (legacy; use Firebase when possible)."""
    id_token: str = Field(..., description="Google ID token from the client")
    native_language: Optional[str] = Field(None, max_length=2, description="Native language code (e.g. 'en', 'fr'); used when creating a new account")
    learning_language: Optional[str] = Field(None, max_length=2, description="Learning language code (e.g. 'en', 'fr'); used when creating a new account")
    login_only: bool = Field(False, description="If true, do not create a new account; return error if not registered")


class AppleLoginRequest(BaseModel):
    """Request body for Apple Sign In login."""
    id_token: str = Field(..., description="Apple identity token from the client")
    email: Optional[str] = Field(None, description="Email (only sent on first sign-in; may be private relay)")
    full_name: Optional[str] = Field(None, description="Full name (only sent on first sign-in)")
    native_language: Optional[str] = Field(None, max_length=2, description="Native language code; used when creating a new account")
    learning_language: Optional[str] = Field(None, max_length=2, description="Learning language code; used when creating a new account")
    login_only: bool = Field(False, description="If true, do not create a new account; return error if not registered")


class AuthResponse(BaseModel):
    """Authentication response schema."""
    user: UserResponse
    access_token: str
    token_type: str = "bearer"
    message: str

