import gradio as gr
import requests
import os
import time
import threading
from fastapi import FastAPI
import uvicorn

# Configuration
GPU_API_BASE = os.environ.get('GPU_API_BASE', 'http://10.20.1.12:8080')
API_GATEWAY_URL = os.environ.get('API_GATEWAY_URL', '')

# FastAPI app for health checks
app = FastAPI()

@app.get("/health")
async def health_check():
    return {"status": "healthy", "service": "frontend"}

def start_gpu_instance():
    """Start the GPU instance via API Gateway"""
    if not API_GATEWAY_URL:
        return "Error: API Gateway URL not configured"
    
    try:
        response = requests.post(f"{API_GATEWAY_URL}/start", timeout=30)
        if response.status_code == 200:
            data = response.json()
            return f"GPU instance starting: {data.get('message', 'Started')}"
        else:
            return f"Error starting GPU: {response.status_code} - {response.text}"
    except Exception as e:
        return f"Error starting GPU: {str(e)}"

def get_gpu_status():
    """Get GPU instance status via API Gateway"""
    if not API_GATEWAY_URL:
        return "Error: API Gateway URL not configured"
    
    try:
        response = requests.get(f"{API_GATEWAY_URL}/status", timeout=10)
        if response.status_code == 200:
            data = response.json()
            status = data.get('status', 'unknown')
            private_ip = data.get('private_ip', 'N/A')
            return f"Status: {status}, IP: {private_ip}"
        else:
            return f"Error getting status: {response.status_code}"
    except Exception as e:
        return f"Error getting status: {str(e)}"

def call_gpu_inference(input_text):
    """Call the GPU backend for inference"""
    if not input_text.strip():
        return "Please enter some text for inference"
    
    # First, touch the API to update access timestamp
    if API_GATEWAY_URL:
        try:
            requests.post(f"{API_GATEWAY_URL}/touch", timeout=5)
        except:
            pass  # Non-critical if this fails
    
    try:
        # Call the GPU backend
        response = requests.post(
            f"{GPU_API_BASE}/infer",
            json={"text": input_text},
            timeout=60
        )
        
        if response.status_code == 200:
            result = response.json()
            return f"GPU Response: {result.get('result', 'No result')}"
        else:
            return f"GPU Error: {response.status_code} - {response.text}"
            
    except requests.exceptions.ConnectionError:
        return "Error: Cannot connect to GPU backend. Make sure it's running."
    except requests.exceptions.Timeout:
        return "Error: GPU inference timed out"
    except Exception as e:
        return f"Error: {str(e)}"

def test_gpu_health():
    """Test GPU backend health"""
    try:
        response = requests.get(f"{GPU_API_BASE}/health", timeout=10)
        if response.status_code == 200:
            return "GPU backend is healthy ✅"
        else:
            return f"GPU backend unhealthy: {response.status_code}"
    except Exception as e:
        return f"GPU backend unreachable: {str(e)}"

# Create Gradio interface
with gr.Blocks(title="Gradio GPU Automation GPU Frontend") as demo:
    gr.Markdown("# Gradio GPU Automation GPU Inference Frontend")
    gr.Markdown("This interface allows you to control the GPU instance and run inference.")
    
    with gr.Tab("GPU Control"):
        gr.Markdown("## GPU Instance Management")
        
        with gr.Row():
            start_btn = gr.Button("Start GPU Instance", variant="primary")
            status_btn = gr.Button("Check Status")
            health_btn = gr.Button("Test GPU Health")
        
        control_output = gr.Textbox(label="Control Output", lines=3)
        
        start_btn.click(start_gpu_instance, outputs=control_output)
        status_btn.click(get_gpu_status, outputs=control_output)
        health_btn.click(test_gpu_health, outputs=control_output)
    
    with gr.Tab("Inference"):
        gr.Markdown("## GPU Inference")
        gr.Markdown("Enter text below to run inference on the GPU backend.")
        
        input_text = gr.Textbox(
            label="Input Text",
            placeholder="Enter text for inference...",
            lines=3
        )
        
        infer_btn = gr.Button("Run Inference", variant="primary")
        
        output_text = gr.Textbox(
            label="Inference Result",
            lines=5
        )
        
        infer_btn.click(
            call_gpu_inference,
            inputs=input_text,
            outputs=output_text
        )
    
    with gr.Tab("System Info"):
        gr.Markdown("## System Information")
        
        info_text = gr.Textbox(
            label="Configuration",
            value=f"GPU API Base: {GPU_API_BASE}\nAPI Gateway URL: {API_GATEWAY_URL or 'Not configured'}",
            lines=3
        )

def run_gradio():
    """Run Gradio interface"""
    demo.launch(
        server_name="0.0.0.0",
        server_port=7860,
        share=False
    )

def run_fastapi():
    """Run FastAPI health check server"""
    uvicorn.run(app, host="0.0.0.0", port=8000)

if __name__ == "__main__":
    # Start FastAPI in a separate thread
    fastapi_thread = threading.Thread(target=run_fastapi, daemon=True)
    fastapi_thread.start()
    
    # Start Gradio (blocking)
    run_gradio()