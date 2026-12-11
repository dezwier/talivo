from typing import Optional

from lfd_account import check_avatar
from pydantic import BaseModel, Field, field_validator
from pydantic_core import PydanticCustomError


class PublicUserResponse(BaseModel):
    """User fields safe to return on public lists, leaderboards, and other profiles."""

    id: int
    username: str
    lang_native: str
    lang_learning: Optional[str] = None
    created_at: str
    full_name: Optional[str] = None
    avatar: str  # resolve_avatar (lfd_account): the stored id, else the user's fallback
    is_subscriber: bool = False
    trophy_write_count: int = 0
    trophy_learn_count: int = 0
    trophy_graduate_count: int = 0

    class Config:
        from_attributes = True


class UserResponse(BaseModel):
    """User response schema (without password)."""
    id: int
    username: str
    email: str
    lang_native: str
    lang_learning: Optional[str] = None
    created_at: str
    full_name: Optional[str] = None
    avatar: str  # resolve_avatar (lfd_account): the stored id, else the user's fallback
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


class AiModelChoice(BaseModel):
    """One kind's pick: "newest" or a model, and the models to choose from (newest first)."""
    selected: str = "newest"
    options: list[str] = []


class AiModelsResponse(BaseModel):
    text: AiModelChoice
    image: AiModelChoice


class UpdateAiModelsRequest(BaseModel):
    """"newest" (or null) follows the newest model; a name pins that model. Omitted: unchanged."""
    text_model: Optional[str] = Field(None, max_length=64)
    image_model: Optional[str] = Field(None, max_length=64)


class RegisterSubscriptionRequest(BaseModel):
    """Register a store subscription (e.g. after Google Play purchase)."""
    store: str = Field(..., description="google_play | app_store")
    purchase_token: str = Field(..., min_length=1, description="Purchase token (Google) or transaction ID (Apple)")
    product_id: str = Field(default="premium", max_length=64, description="Product ID from the store (e.g. talivo_premium_monthly)")
    is_restore: Optional[bool] = Field(
        default=None,
        description="True for StoreKit/Play restore. False for a new purchase. "
        "Omitted (older clients) is treated as restore so admin revoke stays in effect.",
    )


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
    username: Optional[str] = Field(None, min_length=3, max_length=50, description="Username")
    full_name: Optional[str] = Field(None, max_length=200, description="User's full name")
    timezone: Optional[str] = Field(None, max_length=64, description="IANA timezone (e.g. Europe/Brussels) for daily quota")
    avatar: Optional[str] = Field(None, description="One of the shared avatar ids (a01..a24)")

    @field_validator("avatar")
    @classmethod
    def _known_avatar(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return None
        try:
            return check_avatar(value)
        except ValueError as error:
            # Not a bare ValueError: lfd_api's 422 handler cannot put that in JSON.
            raise PydanticCustomError("avatar", str(error)) from None


class FirebaseLoginRequest(BaseModel):
    """Request body for Firebase Auth token exchange (email, Google, Apple)."""
    id_token: str = Field(..., description="Firebase ID token from the client")
    native_language: Optional[str] = Field(None, max_length=2, description="Native language code; used when creating a new account")
    learning_language: Optional[str] = Field(None, max_length=2, description="Learning language code; used when creating a new account")


class AuthResponse(BaseModel):
    """Authentication response schema."""
    user: UserResponse
    access_token: str
    token_type: str = "bearer"
    message: str

