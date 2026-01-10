from flask import Blueprint, request, jsonify
from sqlalchemy import and_
from . import db
from .models import Review

bp = Blueprint('review', __name__, url_prefix='/review')


@bp.route('/reviews', methods=['GET'])
def list_reviews():
    booking_id = request.args.get('booking_id', type=int)
    from_user_id = request.args.get('from_user_id', type=int)
    to_user_id = request.args.get('to_user_id', type=int)

    query = Review.query
    if booking_id is not None:
        query = query.filter_by(booking_id=booking_id)
    if from_user_id is not None:
        query = query.filter_by(from_user_id=from_user_id)
    if to_user_id is not None:
        query = query.filter_by(to_user_id=to_user_id)

    reviews = query.order_by(Review.created_at.desc()).all()
    return jsonify([review.to_dict() for review in reviews]), 200


@bp.route('/reviews/<int:review_id>', methods=['GET'])
def get_review(review_id):
    review = Review.query.get_or_404(review_id)
    return jsonify(review.to_dict()), 200


@bp.route('/reviews', methods=['POST'])
def create_review():
    data = request.get_json() or {}

    required_fields = ['booking_id', 'from_user_id', 'to_user_id', 'stars']
    missing = [field for field in required_fields if field not in data]
    if missing:
        return jsonify({'error': f"Missing required fields: {', '.join(missing)}"}), 400

    stars = data['stars']
    if not (1 <= stars <= 5):
        return jsonify({'error': 'stars must be between 1 and 5'}), 400

    existing = Review.query.filter_by(
        booking_id=data['booking_id'],
        from_user_id=data['from_user_id']
    ).first()
    if existing:
        return jsonify({'error': 'Review already exists for this booking and user'}), 400

    review = Review(
        booking_id=data['booking_id'],
        from_user_id=data['from_user_id'],
        to_user_id=data['to_user_id'],
        stars=stars,
        comment=data.get('comment')
    )

    db.session.add(review)
    db.session.commit()

    return jsonify({'id': review.id, 'message': 'Review created successfully'}), 201


@bp.route('/reviews/<int:review_id>', methods=['PUT'])
def update_review(review_id):
    review = Review.query.get_or_404(review_id)
    data = request.get_json() or {}

    if 'stars' in data:
        if not (1 <= data['stars'] <= 5):
            return jsonify({'error': 'stars must be between 1 and 5'}), 400
        review.stars = data['stars']

    if 'comment' in data:
        review.comment = data['comment']

    for field in ['booking_id', 'from_user_id', 'to_user_id']:
        if field in data:
            setattr(review, field, data[field])

    if 'booking_id' in data or 'from_user_id' in data:
        existing = Review.query.filter(
            Review.id != review.id,
            Review.booking_id == review.booking_id,
            Review.from_user_id == review.from_user_id
        ).first()
        if existing:
            return jsonify({'error': 'Review already exists for this booking and user'}), 400

    db.session.commit()
    return jsonify({'message': 'Review updated successfully'}), 200


@bp.route('/reviews/<int:review_id>', methods=['DELETE'])
def delete_review(review_id):
    review = Review.query.get_or_404(review_id)
    db.session.delete(review)
    db.session.commit()
    return jsonify({'message': 'Review deleted successfully'}), 200

