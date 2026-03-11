"""
Exercise schemas for exercise generation and management.
"""
from typing import Optional, List, Dict, Any
from pydantic import BaseModel, Field


class ExerciseConfigEntry(BaseModel):
    """Configuration entry for exercise generation."""
    types: List[str] = Field(..., description="List of exercise types (one will be selected)")
    per_concept: bool = Field(..., description="Whether to generate per concept or once for all concepts")
    parameters: Optional[Dict[str, Any]] = Field(None, description="Optional parameters for the exercise type")


class ExerciseData(BaseModel):
    """Type-specific exercise data."""
    all_concepts: Optional[List[Dict[str, Any]]] = Field(None, description="All concepts for match/summary exercises")
    blank_percentage: Optional[float] = Field(None, description="Percentage of words to blank in cloze exercises")
    blank_count: Optional[int] = Field(None, description="Exact number of words to blank in cloze exercises")


class Exercise(BaseModel):
    """Represents a single exercise in the learning system."""
    id: str = Field(..., description="Unique exercise identifier")
    type: str = Field(..., description="Exercise type (from ExerciseType enum)")
    concept: Dict[str, Any] = Field(..., description="Concept data for this exercise")
    exercise_data: Optional[Dict[str, Any]] = Field(
        None, 
        description="Type-specific exercise data",
        serialization_alias="exerciseData"  # Use camelCase for JSON serialization to match Dart
    )
    
    class Config:
        populate_by_name = True  # Allow both snake_case and camelCase


class GenerateExercisesRequest(BaseModel):
    """Request to generate exercises from concepts."""
    concepts: List[Dict[str, Any]] = Field(..., description="List of concepts with learning_lemma and native_lemma")
    card_mode: str = Field(..., description="Card mode: 'new' or 'learned'")
    due_concept_ids: Optional[List[int]] = Field(None, description="Optional list of concept IDs that are due for review. If provided, exercises from these concepts will be sorted to come first.")
    lesson_flow: Optional[str] = Field(None, description="Optional exercise flow override (e.g. 'drawer_single').")


class GenerateExercisesResponse(BaseModel):
    """Response containing generated exercises."""
    exercises: List[Exercise] = Field(..., description="List of generated exercises")


class CalculateClozeBlanksRequest(BaseModel):
    """Request to calculate which words to blank in a cloze exercise."""
    phrase: str = Field(..., description="The phrase to process")
    blank_percentage: Optional[float] = Field(None, description="Percentage of words to blank (0.0-1.0)")
    blank_count: Optional[int] = Field(None, description="Exact number of words to blank")


class CalculateClozeBlanksResponse(BaseModel):
    """Response containing blank indices."""
    blank_indices: List[int] = Field(..., description="List of word indices to blank (0-based)")

