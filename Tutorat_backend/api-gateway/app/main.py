from flask import Blueprint, request, jsonify
from .services.routing import route_request

bp = Blueprint('main', __name__)

@bp.route('/<path:path>', methods=['GET', 'POST', 'PUT', 'DELETE', 'PATCH'])
def gateway(path):
    """Route toutes les requêtes vers les services appropriés"""
    return route_request(path, request)

@bp.route('/', methods=['GET'])
def health():
    """Endpoint de santé pour vérifier que l'API Gateway fonctionne"""
    return jsonify({
        'status': 'healthy',
        'service': 'api-gateway'
    }), 200

