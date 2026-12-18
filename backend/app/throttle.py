import hashlib
from datetime import datetime, timezone, timedelta
from fastapi import HTTPException
from sqlalchemy import text
from app.database import engine, settings

def _throttle_keys(request, email):
    return sorted(hashlib.sha256(value.encode()).hexdigest() for value in ('ip:' + request.client.host, 'email:' + email))


def clear_throttle(request, email):
    """Reset counters after a successful login/registration so normal usage is never rate-limited."""
    with engine.begin() as conn:
        for key in _throttle_keys(request, email):
            conn.execute(text('DELETE FROM auth_throttles WHERE key = :key'), {'key': key})


def throttle(request, email):
    now = datetime.now(timezone.utc)
    cutoff = now - timedelta(seconds=settings.auth_rate_window_seconds)
    keys = _throttle_keys(request, email)
    counts = []
    retry_after = settings.auth_rate_window_seconds
    with engine.begin() as conn:
        conn.execute(text('DELETE FROM auth_throttles WHERE window_start < :cutoff'), {'cutoff': now - timedelta(days=1)})
        for key in keys:
            row = conn.execute(text("""INSERT INTO auth_throttles (key, window_start, attempts)
                VALUES (:key, :now, 1) ON CONFLICT (key) DO UPDATE SET
                attempts = CASE WHEN auth_throttles.window_start <= :cutoff THEN 1 ELSE auth_throttles.attempts + 1 END,
                window_start = CASE WHEN auth_throttles.window_start <= :cutoff THEN :now ELSE auth_throttles.window_start END
                RETURNING attempts, window_start"""), {'key': key, 'now': now, 'cutoff': cutoff}).one()
            counts.append(row.attempts)
            if row.attempts > settings.auth_rate_limit:
                remaining = int((row.window_start + timedelta(seconds=settings.auth_rate_window_seconds) - now).total_seconds())
                retry_after = max(1, min(retry_after, remaining))
    if max(counts) > settings.auth_rate_limit:
        minutes = max(1, (retry_after + 59) // 60)
        raise HTTPException(
            429,
            f'พยายามเข้าสู่ระบบหลายครั้งเกินไป กรุณารอ {minutes} นาทีแล้วลองใหม่',
            headers={'Retry-After': str(retry_after)},
        )
