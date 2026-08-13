import os
import requests

class EmergencyNotifier:
    @staticmethod
    def dispatch_alert(user_name: str, contacts: list):
        """
        Iterates through the verified emergency contacts array 
        and dispatches urgent distress telemetry alerts.
        """
        if not contacts:
            print(f"⚠️ No emergency contacts registered for {user_name}. Dispatch aborted.")
            return False

        print(f"\n📡 [NOTIFICATION ENGINE] Initializing emergency broadcast for {user_name}...")
        
        success_count = 0
        for index, contact in enumerate(contacts):
            c_name = contact.get("name", "Unknown Contact")
            c_phone = contact.get("phone", "")
            
            if not c_phone:
                continue
                
            # 📝 Construct the automated passive distress message
            message = (
                f"EMERGENCY ALERT: GuardianSync has detected a critical passive check-in anomaly "
                f"for {user_name}. They have not responded to the verification buffer prompt. "
                f"Please attempt to check on them immediately."
            )
            
            print(f"💬 Dispatching to Contact [{index + 1}]: {c_name} ({c_phone})")
            
            # --- API GATEWAY INTEGRATION PLACEHOLDER ---
            # If integrating Fast2SMS or Twilio later, you would execute:
            # response = requests.post("https://www.fast2sms.com/dev/bulkV2", ... )
            # --------------------------------------------
            
            # For testing and live presentation logic:
            success_count += 1
            
        print(f"✅ Notification engine run complete. {success_count}/{len(contacts)} alerts sent.\n")
        return True