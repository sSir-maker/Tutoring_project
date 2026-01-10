FROM python:3.9-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt

COPY app/ .

CMD ["python", "-m", "flask", "--app", "__init__:create_notification_app", "run", "--host=0.0.0.0", "--port=5000"]

