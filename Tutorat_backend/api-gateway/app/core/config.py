import os

class Config:
    """Configuration de l'API Gateway"""
    SECRET_KEY = os.environ.get('SECRET_KEY') or os.environ.get('JWT_SECRET') or 'api-gateway-secret-key'
    JWT_ALG = os.environ.get('JWT_ALG', 'HS256')
    
    # URLs des services
    AUTH_SERVICE_URL = os.environ.get('AUTH_SERVICE_URL') or 'http://auth-service:5000'
    USER_SERVICE_URL = os.environ.get('USER_SERVICE_URL') or 'http://user-service:5000'
    NOTIFICATION_SERVICE_URL = os.environ.get('NOTIFICATION_SERVICE_URL') or 'http://notification-service:5000'
    MATCHING_SERVICE_URL = os.environ.get('MATCHING_SERVICE_URL') or 'http://matching-service:5000'
    BOOKING_SERVICE_URL = os.environ.get('BOOKING_SERVICE_URL') or 'http://booking-service:5000'
    CHAT_SERVICE_URL = os.environ.get('CHAT_SERVICE_URL') or 'http://chat-service:5000'
    REVIEW_SERVICE_URL = os.environ.get('REVIEW_SERVICE_URL') or 'http://review-service:5000'
    SUBJECT_SERVICE_URL = os.environ.get('SUBJECT_SERVICE_URL') or 'http://subject-service:5000'
    PAYMENTS_SERVICE_URL = os.environ.get('PAYMENTS_SERVICE_URL') or 'http://payments-service:5000'
    UPLOAD_SERVICE_URL = os.environ.get('UPLOAD_SERVICE_URL') or 'http://upload-service:5000'

