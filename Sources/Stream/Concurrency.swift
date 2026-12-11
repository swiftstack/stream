// The concurrency module is imported implicitly on platforms that support
// concurrency. Embedded Swift does not do that, so `async` declarations
// require an explicit import. One import in the module is enough.

import _Concurrency
