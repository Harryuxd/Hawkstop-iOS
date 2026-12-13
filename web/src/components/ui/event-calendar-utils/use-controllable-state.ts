import { useCallback, useState } from "react";

/** A value the parent may control; otherwise kept here, starting from `defaultValue`. */
export function useControllableState<T>(value: T | undefined, defaultValue: T, onChange?: (next: T) => void): [T, (next: T) => void] {
  const [internal, setInternal] = useState(defaultValue);
  const controlled = value !== undefined;
  const current = controlled ? value : internal;
  const set = useCallback((next: T) => {
    if (!controlled) setInternal(next);
    onChange?.(next);
  }, [controlled, onChange]);
  return [current, set];
}
