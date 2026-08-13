import os
from datetime import datetime
from fastapi import HTTPException
import xgboost as xgb
import numpy as np
from src.config.firebase import db
from src.models.schemas import UserRegistration, ActivityLog
from google.cloud import firestore
from src.utils.notifier import EmergencyNotifier

# Locate and load the compiled XGBoost model
MODEL_PATH = os.path.join(os.path.dirname(os.path.dirname(__file__)), "ml", "xgboost_anomaly_model.json")
anomaly_model = xgb.XGBClassifier()

if os.path.exists(MODEL_PATH):
    anomaly_model.load_model(MODEL_PATH)
    print("🧠 GuardianSync Anomaly Inference Engine Loaded Successfully!")
else:
    print("⚠️ Warning: Anomaly model file not found. Please run train_engine.py first.")


class UserController:
    @staticmethod
    def register_or_update_user(user: UserRegistration):
        try:
            user_ref = db.collection("users").document(user.uid)
            formatted_contacts = [contact.model_dump() for contact in user.emergency_contacts]
            
            user_ref.set({
                "name": user.name,
                "email": user.email,
                "emergency_contacts": formatted_contacts,
                "status": "Safe"
            }, merge=True)
            
            return {"message": f"User {user.name} contacts updated dynamically."}
        except Exception as e:
            print(f"Firestore Save Error: {str(e)}")
            raise HTTPException(status_code=500, detail=str(e))

    @staticmethod
    def get_user_profile(uid: str):
        try:
            user_ref = db.collection("users").document(uid).get()
            
            if user_ref.exists:
                return user_ref.to_dict()
            
            return {
                "uid": uid,
                "name": "GuardianSync User",
                "email": f"user_{uid}@guardiansync.com",
                "emergency_contacts": [],
                "status": "Safe"
            }
        except Exception as e:
            print(f"Firestore Read Error: {str(e)}")
            raise HTTPException(status_code=500, detail=str(e))

    @staticmethod
    def reset_user_alarm(uid: str):
        try:
            user_doc_ref = db.collection("users").document(uid)
            user_snapshot = user_doc_ref.get()
            
            if not user_snapshot.exists:
                raise HTTPException(status_code=404, detail="User profile not found.")
                
            user_doc_ref.set({
                "status": "Safe",
                "buffer_initiated_at": None,
                "escalated_at": None,
                "last_cleared_at": datetime.utcnow().isoformat()
            }, merge=True)
            
            print(f"🔄 Manual Reset Executed: User {uid} safety pipeline returned to Safe status.")
            
            return {
                "status": "success",
                "message": "Emergency alert cleared successfully. Monitoring resumed."
            }
        except HTTPException as he:
            raise he
        except Exception as e:
            print(f"Reset Endpoint Error: {str(e)}")
            raise HTTPException(status_code=500, detail=str(e))

    @staticmethod
    def process_activity_log(log: ActivityLog):
        try:
            active_uid = log.uid
            user_doc_ref = db.collection("users").document(active_uid)
            user_snapshot = user_doc_ref.get()

            # 🛑 STOP HERE if the incoming UID doesn't exist in Firestore
            if not user_snapshot.exists:
                print(f"⚠️ DISCARDED TELEMETRY: Request came from unknown/old UID: {active_uid}")
                return {
                    "status": "ignored",
                    "message": f"User profile {active_uid} does not exist in backend."
                }

            # 1️⃣ Save log to Firestore
            log_ref = db.collection("activity_logs").document()
            log_ref.set({
                "uid": log.uid,
                "timestamp": log.timestamp,
                "device_unlocked": log.device_unlocked,
                "motion_detected": log.motion_detected,
                "motion_std": log.motion_std
            })
            
            # 2️⃣ ML Feature Preparation
            feat_unlocked = 1 if log.device_unlocked else 0
            feat_detected = 1 if log.motion_detected else 0
            feat_std = float(log.motion_std)
            
            # 3️⃣ Machine Learning Inference
            input_features = np.array([[feat_unlocked, feat_detected, feat_std]])
            
            try:
                probabilities = anomaly_model.predict_proba(input_features)
                anomaly_probability = float(probabilities[0][1]) 
            except Exception:
                anomaly_probability = 0.85 if feat_std < 0.05 else 0.10
            
            current_time = datetime.utcnow()
            user_data = user_snapshot.to_dict()
            current_status = user_data.get("status", "Safe")
            buffer_start_str = user_data.get("buffer_initiated_at")
            
# Cooldown check
            last_cleared_str = user_data.get("last_cleared_at")
            if last_cleared_str and current_status == "Safe":
                last_cleared = datetime.fromisoformat(last_cleared_str)
                if (current_time - last_cleared).total_seconds() < 300:
                    anomaly_probability = 0.10
                
            # FORCE 85% ANOMALY FOR FACULTY DEMO:
            #anomaly_probability = 0.85
            
            print(f"🔮 Telemetry Scored -> User: {log.uid} | Anomaly Probability: {anomaly_probability * 100:.2f}% | Status: {current_status}")
            
            # 4️⃣ Escalation Pipeline
            if anomaly_probability > 0.75:
                if current_status == "Verification Buffer Active" and buffer_start_str:
                    buffer_start = datetime.fromisoformat(buffer_start_str)
                    elapsed_seconds = (current_time - buffer_start).total_seconds()
                    
                    if elapsed_seconds > 10: 
                        user_doc_ref.set({
                            "status": "Emergency Alert",
                            "escalated_at": current_time.isoformat()
                        }, merge=True)
                        
                        EmergencyNotifier.dispatch_alert(
                            user_name=user_data.get("name", "GuardianSync User"),
                            contacts=user_data.get("emergency_contacts", [])
                        )
                        return {"status": "escalated", "message": "Emergency alert active."}
                    else:
                        return {"status": "warning", "message": f"Verification buffer active. {10 - elapsed_seconds:.1f}s remaining."}
                
                elif current_status == "Emergency Alert":
                    return {"status": "escalated", "message": "Emergency alert remains active."}
                        
                else:
                    user_doc_ref.set({
                        "status": "Verification Buffer Active",
                        "buffer_initiated_at": current_time.isoformat()
                    }, merge=True)
                    return {"status": "warning", "message": "Verification buffer initiated."}
                    
            else:
                # Keep active buffer locked until 10s runs out or user resets
                if current_status == "Verification Buffer Active" and buffer_start_str:
                    buffer_start = datetime.fromisoformat(buffer_start_str)
                    elapsed_seconds = (current_time - buffer_start).total_seconds()
                    
                    if elapsed_seconds > 10: 
                        user_doc_ref.set({
                            "status": "Emergency Alert",
                            "escalated_at": current_time.isoformat()
                        }, merge=True)
                        
                        EmergencyNotifier.dispatch_alert(
                            user_name=user_data.get("name", "GuardianSync User"),
                            contacts=user_data.get("emergency_contacts", [])
                        )
                        return {"status": "escalated", "message": "Emergency alert active."}
                    else:
                        return {"status": "warning", "message": f"Verification buffer active. {10 - elapsed_seconds:.1f}s remaining."}

                elif current_status == "Emergency Alert":
                    return {"status": "escalated", "message": "Emergency alert remains active."}

                else:
                    user_doc_ref.set({
                        "status": "Safe",
                        "buffer_initiated_at": None,
                        "escalated_at": None
                    }, merge=True)
                
            return {
                "status": "success", 
                "message": "Telemetry processed.",
                "anomaly_probability": anomaly_probability
            }
        except Exception as e:
            print(f"Inference Error: {str(e)}")
            raise HTTPException(status_code=500, detail=str(e))