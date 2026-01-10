# service_client.py - Utilitaire pour appels inter-services
import os
import requests
from typing import Optional, Dict, Any, List
import math

class ServiceClient:
    """Client pour appels inter-services"""
    
    @staticmethod
    def _get_service_url(service_name: str) -> str:
        """Récupère l'URL d'un service depuis les variables d'environnement"""
        env_key = f'{service_name.upper()}_SERVICE_URL'
        defaults = {
            'USER': 'http://user-service:5000',
            'SUBJECT': 'http://subject-service:5000',
            'REVIEW': 'http://review-service:5000',
            'NOTIFICATION': 'http://notification-service:5000',
        }
        return os.environ.get(env_key, defaults.get(service_name.upper(), f'http://{service_name}-service:5000'))
    
    @staticmethod
    def get_user(user_id: int) -> Optional[Dict[str, Any]]:
        """Récupère un utilisateur depuis user-service"""
        try:
            url = f"{ServiceClient._get_service_url('USER')}/users/{user_id}"
            response = requests.get(url, timeout=5)
            if response.status_code == 200:
                return response.json()
        except Exception as e:
            print(f"Erreur récupération utilisateur {user_id}: {e}")
        return None
    
    @staticmethod
    def is_tutor(user_id: int) -> bool:
        """Vérifie si un utilisateur est un tuteur"""
        user = ServiceClient.get_user(user_id)
        return user and user.get('is_tutor', False)
    
    @staticmethod
    def get_tutor_subjects(tutor_id: int) -> List[int]:
        """Récupère les IDs des matières d'un tuteur depuis subject-service"""
        try:
            url = f"{ServiceClient._get_service_url('SUBJECT')}/subject/tutor/{tutor_id}"
            response = requests.get(url, timeout=5)
            if response.status_code == 200:
                subjects = response.json()
                return [s.get('subject_id') for s in subjects if s.get('subject_id')]
        except Exception as e:
            print(f"Erreur récupération matières tuteur {tutor_id}: {e}")
        return []
    
    @staticmethod
    def get_subject(subject_id: int) -> Optional[Dict[str, Any]]:
        """Récupère une matière depuis subject-service"""
        try:
            url = f"{ServiceClient._get_service_url('SUBJECT')}/subject/{subject_id}"
            response = requests.get(url, timeout=5)
            if response.status_code == 200:
                return response.json()
        except Exception as e:
            print(f"Erreur récupération matière {subject_id}: {e}")
        return None
    
    @staticmethod
    def calculate_distance(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
        """Calcule la distance en km entre deux points (formule haversine)"""
        R = 6371  # Rayon de la Terre en km
        dlat = math.radians(lat2 - lat1)
        dlon = math.radians(lon2 - lon1)
        a = (math.sin(dlat / 2) ** 2 +
             math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) *
             math.sin(dlon / 2) ** 2)
        c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
        return R * c
    
    @staticmethod
    def get_tutors_for_subject(subject_id: int, on_duty_only: bool = False) -> List[Dict[str, Any]]:
        """Récupère les tuteurs qui enseignent une matière"""
        try:
            url = f"{ServiceClient._get_service_url('USER')}/users"
            params = {'is_tutor': True}
            if on_duty_only:
                params['is_on_duty'] = True
            response = requests.get(url, params=params, timeout=5)
            if response.status_code == 200:
                tutors = response.json()
                # Filtrer par matière (nécessite vérification via subject-service)
                filtered = []
                for tutor in tutors:
                    tutor_subjects = ServiceClient.get_tutor_subjects(tutor['id'])
                    if subject_id in tutor_subjects:
                        filtered.append(tutor)
                return filtered
        except Exception as e:
            print(f"Erreur récupération tuteurs pour matière {subject_id}: {e}")
        return []
    
    @staticmethod
    def get_tutor_rating(tutor_id: int) -> Dict[str, Any]:
        """Récupère la note moyenne d'un tuteur depuis review-service"""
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
    
    @staticmethod
    def create_booking(student_id: int, tutor_id: int, availability_id: int, 
                       scheduled_for: str, help_request_id: int = None) -> Optional[Dict[str, Any]]:
        """Crée une réservation via booking-service"""
        try:
            url = f"{os.environ.get('BOOKING_SERVICE_URL', 'http://booking-service:5000')}/booking/bookings"
            payload = {
                'student_id': student_id,
                'tutor_id': tutor_id,
                'availability_id': availability_id,
                'scheduled_for': scheduled_for,
            }
            if help_request_id:
                payload['help_request_id'] = help_request_id
            
            response = requests.post(url, json=payload, timeout=5)
            if response.status_code in [200, 201]:
                return response.json()
        except Exception as e:
            print(f"Erreur création booking: {e}")
        return None

