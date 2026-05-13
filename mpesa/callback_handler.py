from __future__ import annotations

import hashlib
import hmac
import ipaddress
import time
from dataclasses import dataclass
from datetime import datetime, timezone


@dataclass
class WebhookResult:
    accepted: bool
    reason: str
    status_code: int = 200


class NonceStore:
    def __init__(self) -> None:
        self._nonces: dict[str, float] = {}

    def set_nx(self, nonce: str, ttl_seconds: int) -> bool:
        now = time.time()
        for key, expires_at in list(self._nonces.items()):
            if expires_at <= now:
                self._nonces.pop(key, None)
        if nonce in self._nonces:
            return False
        self._nonces[nonce] = now + ttl_seconds
        return True


class WebhookSecurity:
    def __init__(self, shared_secret: str, allowed_cidrs: list[str], nonce_store: NonceStore | None = None) -> None:
        self.shared_secret = shared_secret.encode()
        self.allowed_cidrs = [ipaddress.ip_network(cidr) for cidr in allowed_cidrs]
        self.nonce_store = nonce_store or NonceStore()

    def verify_hmac(self, body: bytes, signature: str) -> bool:
        digest = hmac.new(self.shared_secret, body, hashlib.sha256).hexdigest()
        return hmac.compare_digest(digest, signature)

    def validate_timestamp(self, ts_epoch: int, max_skew_seconds: int = 300) -> bool:
        now = int(datetime.now(timezone.utc).timestamp())
        return abs(now - ts_epoch) <= max_skew_seconds

    def check_ip(self, remote_ip: str) -> bool:
        address = ipaddress.ip_address(remote_ip)
        return any(address in network for network in self.allowed_cidrs)

    def process_callback(
        self,
        *,
        body: bytes,
        signature: str,
        timestamp: int,
        nonce: str,
        remote_ip: str,
    ) -> WebhookResult:
        if not self.verify_hmac(body, signature):
            return WebhookResult(accepted=False, reason="invalid_hmac")
        if not self.validate_timestamp(timestamp):
            return WebhookResult(accepted=False, reason="stale_timestamp")
        if not self.nonce_store.set_nx(nonce, ttl_seconds=600):
            return WebhookResult(accepted=False, reason="replayed_nonce")
        if not self.check_ip(remote_ip):
            return WebhookResult(accepted=False, reason="ip_not_allowlisted")
        return WebhookResult(accepted=True, reason="accepted")
