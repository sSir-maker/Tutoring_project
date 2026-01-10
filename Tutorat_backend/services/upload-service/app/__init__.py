from flask import Flask, send_from_directory
import os

def create_upload_app():
    app = Flask(__name__)
    
    # Créer le dossier uploads s'il n'existe pas
    upload_dir = os.environ.get('UPLOAD_DIR', './static/uploads')
    os.makedirs(upload_dir, exist_ok=True)
    app.config['UPLOAD_DIR'] = upload_dir
    app.config['PUBLIC_BASE_URL'] = os.environ.get('PUBLIC_BASE_URL', 'http://127.0.0.1:8000')
    
    from . import routes
    app.register_blueprint(routes.bp)
    
    # Servir les fichiers statiques
    @app.route('/static/uploads/<filename>')
    def serve_upload(filename):
        """Sert les fichiers uploadés"""
        return send_from_directory(upload_dir, filename)
    
    return app

