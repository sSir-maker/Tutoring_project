# service_client.py - Utilitaire pour appels inter-services
import os
import requests
from typing import Optional, Dict, Any, List

class ServiceClient:
    """Client pour appels inter-services"""
    
    @staticmethod
    def _get_service_url(service_name: str) -> str:
        """Récupère l'URL d'un service depuis les variables d'environnement"""
        env_key = f'{service_name.upper()}_SERVICE_URL'
        defaults = {
            'SUBJECT': 'http://subject-service:5000',
            'REVIEW': 'http://review-service:5000',
            'MATCHING': 'http://matching-service:5000',
            'NOTIFICATION': 'http://notification-service:5000',
            'BOOKING': 'http://booking-service:5000',
        }
        return os.environ.get(env_key, defaults.get(service_name.upper(), f'http://{service_name}-service:5000'))
    
    @staticmethod
    def get_tutor_subjects(tutor_id: int) -> List[Dict[str, Any]]:
        """Récupère les matières d'un tuteur depuis subject-service"""
        try:
            url = f"{ServiceClient._get_service_url('SUBJECT')}/subject/tutor/{tutor_id}"
            response = requests.get(url, timeout=5)
            if response.status_code == 200:
                return response.json()
        except Exception as e:
            print(f"Erreur récupération matières tuteur {tutor_id}: {e}")
        return []
    
    @staticmethod
    def get_tutor_reviews(tutor_id: int) -> Dict[str, Any]:
        """Récupère les notes d'un tuteur depuis review-service"""
        try:
            url = f"{ServiceClient._get_service_url('REVIEW')}/review/reviews"
            response = requests.get(url, params={'to_user_id': tutor_id}, timeout=5)
            if response.status_code == 200:
                reviews = response.json()
                if reviews:
                    ratings = [r.get('stars', 0) for r in reviews if r.get('stars')]
                    avg = sum(ratings) / len(ratings) if ratings else None
                    return {
                        'average_rating': round(avg, 2) if avg else None,
                        'reviews_count': len(reviews)
                    }
        except Exception as e:
            print(f"Erreur récupération notes tuteur {tutor_id}: {e}")
        return {'average_rating': None, 'reviews_count': 0}
    
    @staticmethod
    def notify_tutors(tutor_ids: List[int], title: str, body: str, data: Dict[str, Any]):
        """Notifie des tuteurs via notification-service"""
        try:
            url = f"{ServiceClient._get_service_url('NOTIFICATION')}/notification/send"
            payload = {
                'user_ids': tutor_ids,
                'title': title,
                'body': body,
                'data': data
            }
            requests.post(url, json=payload, timeout=5)
        except Exception as e:
            print(f"Erreur notification tuteurs: {e}")

