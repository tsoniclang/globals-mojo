# Copying a value

`src/clone.ts` is the common form. The `Copyable` bound selects a value
for which the language supplies a copy. Call `copy` once and return that
result. Nested lists and maps follow the same ownership rules as a
direct copy. No native clone, serialization step or object table is
needed. The installed client `clone/host-copy.ts` observes the original
and copied values after mutation.

### Files of clone

- `src/clone.ts`
