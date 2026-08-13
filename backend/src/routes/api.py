from fastapi import APIRouter, HTTPException, status
import logging
from typing import Dict, Any

from src.config.firebase import db
from src.models.schemas import (
    UserRegistration,
    ActivityLog,
    OnboardingRequest
)
from src.controllers.user_controller import UserController

router = APIRouter()

# ------------------------------------------------------------------
# ONBOARDING
# ------------------------------------------------------------------

@router.post("/users/onboard", status_code=status.HTTP_200_OK)
async def onboard_user(data: OnboardingRequest):
    try:
        if not data.uid:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST, 
                detail="User ID (uid) is required"
            )

        payload_data = data.dict(exclude_unset=True)
        user_ref = db.collection("users").document(data.uid)
        user_ref.set(payload_data, merge=True)

        return {
            "status": "success",
            "message": "Onboarding details saved successfully",
            "uid": data.uid
        }

    except Exception as e:
        logging.error(f"Error during user onboarding: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to process onboarding: {str(e)}"
        )


# ------------------------------------------------------------------
# USER PROFILE SYNC & FETCH
# ------------------------------------------------------------------

@router.get("/users/{uid}", status_code=status.HTTP_200_OK)
async def get_user_profile(uid: str):
    try:
        doc_ref = db.collection("users").document(uid)
        doc = doc_ref.get()

        if not doc.exists:
            return {
                "uid": uid,
                "onboarding_completed": False,
                "age": 0,
                "medical_conditions": [],
                "medication": None
            }

        return doc.to_dict()

    except Exception as e:
        logging.error(f"Error fetching user profile for {uid}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch user profile: {str(e)}"
        )


@router.post("/users", status_code=status.HTTP_200_OK)
async def create_or_sync_user(data: UserRegistration):
    try:
        user_ref = db.collection("users").document(data.uid)
        user_ref.set(data.dict(), merge=True)
        return {"status": "success", "message": "User registered successfully"}

    except Exception as e:
        logging.error(f"Error registering user: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to register user: {str(e)}"
        )


# ------------------------------------------------------------------
# ACTIVITY LOGS & XGBOOST TELEMETRY SCORING
# ------------------------------------------------------------------

@router.post("/logs", status_code=status.HTTP_200_OK)
async def record_activity_log(data: ActivityLog):
    """
    Stores telemetry logs AND triggers XGBoost model scoring for passive check-in.
    If anomaly probability >= 85%, dispatches real SMS alerts to emergency contacts.
    """
    try:
        # Hand off processing directly to UserController
        result = UserController.process_activity_log(data)
        return result

    except Exception as e:
        logging.error(f"Error saving log: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save activity log: {str(e)}"
        )


@router.post("/users/{uid}/reset", status_code=status.HTTP_200_OK)
async def reset_user_safety_status(uid: str):
    """
    Handles manual safety reset when user dismisses pre-alarm state.
    """
    try:
        user_ref = db.collection("users").document(uid)
        user_ref.set({"status": "Safe"}, merge=True)
        print(f"🔄 Manual Reset Executed: User {uid} safety pipeline returned to Safe status.")
        return {"status": "success", "message": "Safety status reset to Safe"}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))