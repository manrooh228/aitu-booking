import os
import tempfile
import unittest
from pathlib import Path

from fastapi.testclient import TestClient

_db = tempfile.TemporaryDirectory()
os.environ['DATABASE_URL'] = f"sqlite:///{Path(_db.name) / 'test.db'}"
os.environ['ENVIRONMENT'] = 'development'
os.environ['AUTH_DEV_CODE'] = '1'

from app.main import app, SessionLocal, User, Verification, utcnow  # noqa: E402


class AuthTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        with SessionLocal() as db:
            db.query(Verification).delete()
            db.query(User).delete()
            db.commit()

    def test_register_verify_login_logout(self):
        data = {'name': 'Test Student', 'email': '  TEST@ASTANAIT.EDU.KZ  ', 'password': 'Password123'}
        response = self.client.post('/auth/register', json=data)
        self.assertEqual(response.status_code, 202)
        self.assertEqual(response.json()['email'], 'test@astanait.edu.kz')
        self.assertEqual(self.client.post('/auth/login', json={'email': data['email'], 'password': data['password']}).status_code, 403)
        self.assertEqual(self.client.post('/auth/verify-email', json={'email': data['email'], 'code': '000000'}).status_code, 400)
        response = self.client.post('/auth/verify-email', json={'email': data['email'], 'code': '123456'})
        self.assertEqual(response.status_code, 200)
        token = response.json()['access_token']
        self.assertIsNone(response.json()['user']['student_id'])
        headers = {'Authorization': f'Bearer {token}'}
        self.assertEqual(self.client.get('/auth/me', headers=headers).json()['name'], 'Test Student')
        self.assertEqual(self.client.post('/auth/logout', headers=headers).status_code, 204)
        self.assertEqual(self.client.get('/auth/me', headers=headers).status_code, 401)
        self.assertEqual(self.client.post('/auth/login', json={'email': data['email'], 'password': 'wrong'}).status_code, 401)
        self.assertEqual(self.client.post('/auth/login', json={'email': data['email'], 'password': data['password']}).status_code, 200)

    def test_domain_password_duplicate_and_resend(self):
        data = {'name': 'Test', 'email': 'x@astanait.edu.kz', 'password': 'Password123'}
        for email in ['x@gmail.com', 'x@astanait.edu.kz.evil.com', 'x@sub.astanait.edu.kz']:
            self.assertEqual(self.client.post('/auth/register', json={**data, 'email': email}).status_code, 422)
        self.assertEqual(self.client.post('/auth/register', json={**data, 'password': 'short'}).status_code, 422)
        self.assertEqual(self.client.post('/auth/register', json=data).status_code, 202)
        self.assertEqual(self.client.post('/auth/register', json=data).status_code, 409)
        self.assertEqual(self.client.post('/auth/resend-code', json={'email': data['email']}).status_code, 429)
        with SessionLocal() as db:
            record = db.get(Verification, 1)
            record.resend_after = utcnow()
            db.commit()
        self.assertEqual(self.client.post('/auth/resend-code', json={'email': data['email']}).status_code, 202)


if __name__ == '__main__':
    unittest.main()
