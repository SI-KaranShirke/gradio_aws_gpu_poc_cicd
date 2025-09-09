from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import uvicorn
import torch
import time
import os
import logging

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# FastAPI app
app = FastAPI(title="Gradio GPU Automation GPU Backend", version="1.0.0")

# Request/Response models
class InferenceRequest(BaseModel):
    text: str

class InferenceResponse(BaseModel):
    result: str
    processing_time: float
    gpu_available: bool

# Global variables
model_loaded = False
device = None

def initialize_gpu():
    """Initialize GPU and check availability"""
    global device
    
    if torch.cuda.is_available():
        device = torch.device("cuda")
        gpu_name = torch.cuda.get_device_name(0)
        gpu_memory = torch.cuda.get_device_properties(0).total_memory / 1024**3
        logger.info(f"GPU available: {gpu_name} ({gpu_memory:.1f} GB)")
        return True
    else:
        device = torch.device("cpu")
        logger.warning("GPU not available, using CPU")
        return False

def load_model():
    """Load a simple model for demonstration"""
    global model_loaded
    
    try:
        # For demo purposes, we'll just simulate model loading
        # In a real scenario, you'd load your actual model here
        logger.info("Loading model...")
        time.sleep(2)  # Simulate loading time
        model_loaded = True
        logger.info("Model loaded successfully")
        return True
    except Exception as e:
        logger.error(f"Error loading model: {e}")
        return False

def simple_inference(text: str) -> str:
    """
    Simple inference function for demonstration
    In a real scenario, this would use your actual model
    """
    if not model_loaded:
        raise HTTPException(status_code=503, detail="Model not loaded")
    
    # Simulate GPU computation
    if device and device.type == "cuda":
        # Create a simple tensor operation on GPU
        x = torch.randn(1000, 1000, device=device)
        y = torch.matmul(x, x.T)
        result = torch.sum(y).item()
        
        # Simple text processing simulation
        processed_text = f"GPU processed: '{text}' -> Result: {result:.2f}"
    else:
        # CPU fallback
        processed_text = f"CPU processed: '{text}' -> Length: {len(text)} chars"
    
    return processed_text

@app.on_event("startup")
async def startup_event():
    """Initialize the application on startup"""
    logger.info("Starting GPU backend server...")
    
    gpu_available = initialize_gpu()
    if gpu_available:
        logger.info("GPU initialization successful")
    
    model_success = load_model()
    if model_success:
        logger.info("Model loading successful")
    else:
        logger.error("Model loading failed")

@app.get("/health")
async def health_check():
    """Health check endpoint"""
    gpu_available = torch.cuda.is_available()
    gpu_memory_used = 0
    gpu_memory_total = 0
    
    if gpu_available:
        gpu_memory_used = torch.cuda.memory_allocated(0) / 1024**3
        gpu_memory_total = torch.cuda.get_device_properties(0).total_memory / 1024**3
    
    return {
        "status": "healthy",
        "service": "gpu-backend",
        "model_loaded": model_loaded,
        "gpu_available": gpu_available,
        "gpu_memory_used_gb": round(gpu_memory_used, 2),
        "gpu_memory_total_gb": round(gpu_memory_total, 2),
        "device": str(device) if device else "unknown"
    }

@app.post("/infer", response_model=InferenceResponse)
async def run_inference(request: InferenceRequest):
    """Run inference on the provided text"""
    
    if not request.text.strip():
        raise HTTPException(status_code=400, detail="Text input cannot be empty")
    
    start_time = time.time()
    
    try:
        # Run inference
        result = simple_inference(request.text)
        
        processing_time = time.time() - start_time
        
        logger.info(f"Inference completed in {processing_time:.2f}s")
        
        return InferenceResponse(
            result=result,
            processing_time=processing_time,
            gpu_available=torch.cuda.is_available()
        )
        
    except Exception as e:
        logger.error(f"Inference error: {e}")
        raise HTTPException(status_code=500, detail=f"Inference failed: {str(e)}")

@app.get("/")
async def root():
    """Root endpoint"""
    return {
        "message": "Gradio GPU Automation GPU Backend API",
        "version": "1.0.0",
        "endpoints": {
            "health": "/health",
            "inference": "/infer",
            "docs": "/docs"
        }
    }

@app.get("/status")
async def get_status():
    """Get detailed status information"""
    gpu_info = {}
    
    if torch.cuda.is_available():
        gpu_info = {
            "gpu_count": torch.cuda.device_count(),
            "current_device": torch.cuda.current_device(),
            "device_name": torch.cuda.get_device_name(0),
            "memory_allocated": torch.cuda.memory_allocated(0),
            "memory_reserved": torch.cuda.memory_reserved(0),
            "memory_total": torch.cuda.get_device_properties(0).total_memory
        }
    
    return {
        "service": "gpu-backend",
        "model_loaded": model_loaded,
        "device": str(device) if device else "unknown",
        "gpu_available": torch.cuda.is_available(),
        "gpu_info": gpu_info,
        "torch_version": torch.__version__
    }

if __name__ == "__main__":
    # Run the server
    uvicorn.run(
        app,
        host="0.0.0.0",
        port=8080,
        log_level="info"
    )