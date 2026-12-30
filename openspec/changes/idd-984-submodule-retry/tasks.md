## 1. Regression tests

- [x] 1.1 Reproduce a transient transport failure that recovers on the second checkout, and verify destruction/publication does not occur on retry exhaustion.
- [x] 1.2 Verify no retry on an unrelated error.

## 2. Implementation

- [x] 2.1 Retry one recognized transport interruption using the existing pinned invocation.
- [ ] 2.2 Complete repository CI and the maintainer's normal independent verification and Spectra archive.
