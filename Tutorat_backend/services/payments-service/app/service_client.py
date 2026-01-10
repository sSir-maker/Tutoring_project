# service_client.py - Utilitaire pour appels inter-services
import os
import requests
from typing import Optional, Dict, Any

class ServiceClient:
    """Client pour appels inter-services"""
    
    @staticmethod
    def _get_service_url(service_name: str) -> str:
        """Récupère l'URL d'un service depuis les variables d'environnement"""
        env_key = f'{service_name.upper()}_SERVICE_URL'
        defaults = {
            'BOOKING': 'http://booking-service:5000',
            'MATCHING': 'http://matching-service:5000',
        }
        return os.environ.get(env_key, defaults.get(service_name.upper(), f'http://{service_name}-service:5000'))
    
    @staticmethod
    def get_booking(booking_id: int) -> Optional[Dict[str, Any]]:
        """Récupère une réservation depuis booking-service"""
        try:
            url = f"{ServiceClient._get_service_url('BOOKING')}/booking/instant-bookings/{booking_id}"
            response = requests.get(url, timeout=5)
            if response.status_code == 200:
                return response.json()
        except Exception as e:
            print(f"Erreur récupération booking {booking_id}: {e}")
        return None
    
    @staticmethod
    def update_booking_status(booking_id: int, status: str):
        """Met à jour le statut d'une réservation"""
        try:
            url = f"{ServiceClient._get_service_url('BOOKING')}/booking/instant-bookings/{booking_id}"
            response = requests.put(url, json={'status': status}, timeout=5)
            return response.status_code == 200
        except Exception as e:
            print(f"Erreur mise à jour booking {booking_id}: {e}")
        return False
    
    @staticmethod
    def get_price_estimate(help_request_id: int) -> Optional[Dict[str, Any]]:
        """Récupère l'estimation de prix depuis matching-service"""
        try:
            # Récupérer la demande d'aide
            url = f"{ServiceClient._get_service_url('MATCHING')}/matching/help-requests/{help_request_id}"
            response = requests.get(url, timeout=5)
            if response.status_code == 200:
                hr = response.json()
                # Appeler pricing/estimate
                estimate_url = f"{ServiceClient._get_service_url('MATCHING')}/pricing/estimate"
                params = {
                    'subject_id': hr.get('subject_id'),
                    'latitude': hr.get('latitude') or 45.5017,
                    'longitude': hr.get('longitude') or -73.5673,
                    'duration_min': hr.get('duration_min') or 60,
                    'mode': hr.get('mode') or 'online',
                }
                estimate_response = requests.get(estimate_url, params=params, timeout=5)
                if estimate_response.status_code == 200:
                    return estimate_response.json()
        except Exception as e:
            print(f"Erreur récupération estimation prix: {e}")
        return None

