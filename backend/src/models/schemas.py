from pydantic import BaseModel, EmailStr
from typing import List, Optional

# 1️⃣ Emergency Contact Schema
class EmergencyContact(BaseModel):
    name: str
    phone: str

# 2️⃣ User Registration Schema
class UserRegistration(BaseModel):
    uid: str
    name: str
    email: EmailStr
    emergency_contacts: List[EmergencyContact]

# 3️⃣ Activity Log Schema
class ActivityLog(BaseModel):
    uid: str
    timestamp: str
    device_unlocked: bool
    motion_detected: bool
    motion_std: float  

# 4️⃣ Medication Data Schema
class MedicationData(BaseModel):
    name: Optional[str] = None
    reminder_time: Optional[str] = None

# 5️⃣ Onboarding Payload Schema
class OnboardingRequest(BaseModel):
    uid: str
    age: int
    medical_conditions: List[str]
    medication: Optional[MedicationData] = None
    onboarding_completed: bool = True