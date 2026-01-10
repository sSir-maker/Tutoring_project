from flask import Blueprint, request, jsonify, current_app
from werkzeug.utils import secure_filename
from datetime import datetime
import os

bp = Blueprint('upload', __name__, url_prefix='/upload')

ALLOWED_EXTENSIONS = {'.png', '.jpg', '.jpeg', '.webp', '.gif'}

def allowed_file(filename):
    return os.path.splitext(filename.lower())[-1] in ALLOWED_EXTENSIONS

@bp.route('/', methods=['POST'])
def upload_file():
    """Upload d'image (multipart). Stockée sous static/uploads/."""
    if 'file' not in request.files:
        return jsonify({'error': 'Aucun fichier fourni'}), 400
    
    file = request.files['file']
    if file.filename == '':
        return jsonify({'error': 'Nom de fichier vide'}), 400
    
    if not allowed_file(file.filename):
        return jsonify({'error': 'Format non supporté. Formats acceptés: png, jpg, jpeg, webp, gif'}), 400
    
    # Générer un nom unique
    ext = os.path.splitext(file.filename)[-1].lower()
    ts = datetime.utcnow().strftime("%Y%m%d%H%M%S%f")
    fname = f"{ts}{ext}"
    
    upload_dir = current_app.config['UPLOAD_DIR']
    path = os.path.join(upload_dir, fname)
    
    file.save(path)
    
    public_base = current_app.config['PUBLIC_BASE_URL'].rstrip('/')
    url = f"{public_base}/static/uploads/{fname}"
    
    return jsonify({'url': url}), 200

