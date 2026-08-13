from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from dotenv import load_dotenv

# Load environment variables (.env) before loading routes/controllers
load_dotenv()

from src.routes.api import router as api_router

app = FastAPI(title="GuardianSync Engine Architecture")

# Allow requests from Flutter frontend / mobile devices
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Mount clean modular routes
app.include_router(api_router, prefix="/api")

@app.get("/")
def health_check():
    return {"status": "healthy", "service": "GuardianSync Backend"}