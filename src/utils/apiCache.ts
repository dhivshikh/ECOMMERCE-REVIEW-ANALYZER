type CacheRecord<T> = {
  value: T;
  expiresAt: number;
};

const cache = new Map<string, CacheRecord<unknown>>();

export async function withCache<T>(
  key: string,
  ttlMs: number,
  factory: () => Promise<T>,
): Promise<T> {
  const now = Date.now();
  const cached = cache.get(key) as CacheRecord<T> | undefined;

  if (cached && cached.expiresAt > now) {
    return cached.value;
  }

  const value = await factory();
  cache.set(key, { value, expiresAt: now + ttlMs });
  return value;
}

export function bustCache(prefix?: string) {
  if (!prefix) {
    cache.clear();
    return;
  }

  Array.from(cache.keys()).forEach((key) => {
    if (key.startsWith(prefix)) {
      cache.delete(key);
    }
  });
}
