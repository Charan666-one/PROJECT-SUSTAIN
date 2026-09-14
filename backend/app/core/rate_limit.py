"""
Shared rate limiter (slowapi). Protects the auth endpoints — especially the
patient portal's phone + 6-digit access-code login — from brute force.

Keyed by client IP. In production behind a proxy/load balancer, ensure the real
client IP is forwarded (Render/managed platforms set X-Forwarded-For, which
slowapi's get_remote_address honours when the app trusts the proxy).
"""
from slowapi import Limiter
from slowapi.util import get_remote_address

limiter = Limiter(key_func=get_remote_address, default_limits=[])
