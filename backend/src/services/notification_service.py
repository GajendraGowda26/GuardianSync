import os
import logging
from dotenv import load_dotenv
from twilio.rest import Client
from twilio.base.exceptions import TwilioRestException

load_dotenv()

# Retrieve Credentials
TWILIO_ACCOUNT_SID = os.getenv("TWILIO_ACCOUNT_SID")
TWILIO_AUTH_TOKEN = os.getenv("TWILIO_AUTH_TOKEN")
TWILIO_PHONE_NUMBER = os.getenv("TWILIO_PHONE_NUMBER")

# Initialize Twilio Client
twilio_client = None
if TWILIO_ACCOUNT_SID and TWILIO_AUTH_TOKEN:
    try:
        twilio_client = Client(TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN)
        print("✅ Twilio SMS Client initialized successfully.")
    except Exception as e:
        print(f"⚠️ Failed to initialize Twilio Client: {e}")
else:
    print("⚠️ Twilio credentials missing from .env file.")

def format_phone_number(phone: str) -> str:
    """Ensure phone number is in E.164 format (e.g., +917204132239)."""
    cleaned = "".join(filter(str.isdigit, str(phone)))
    if len(cleaned) == 10:
        return f"+91{cleaned}"  # Default to India (+91) for 10-digit numbers
    elif not str(phone).startswith("+"):
        return f"+{cleaned}"
    return phone

def send_emergency_sms(recipient_phone: str, recipient_name: str, user_name: str = "GuardianSync User") -> bool:
    """Dispatches a real SMS emergency alert to an emergency contact's mobile phone."""
    formatted_phone = format_phone_number(recipient_phone)
    
    # Clean, concise message structure to comply with carrier DND policies on trial numbers
    message_body = f"GuardianSync Alert: {user_name} needs attention. Please check in on them immediately."

    print(f"📡 [NOTIFICATION ENGINE] Attempting SMS dispatch to {recipient_name} ({formatted_phone})...")

    if not twilio_client:
        print("❌ SMS dispatch skipped: Twilio client is not initialized.")
        return False

    try:
        message = twilio_client.messages.create(
            body=message_body,
            from_=TWILIO_PHONE_NUMBER,
            to=formatted_phone
        )
        print(f"✅ SMS successfully sent to {formatted_phone}! Message SID: {message.sid}")
        return True
    except TwilioRestException as e:
        print(f"❌ Twilio API Error sending SMS to {formatted_phone}: {e.msg} (Code: {e.code})")
        if e.code == 21608:
            print("💡 TIP: On Twilio Trial accounts, destination numbers MUST be added to 'Verified Caller IDs' in the Twilio Console.")
        return False
    except Exception as e:
        print(f"❌ Unexpected Error sending SMS: {e}")
        return False