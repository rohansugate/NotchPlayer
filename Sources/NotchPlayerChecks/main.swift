#if DEBUG
import Foundation

// The app's checks are this binary: the app never ships them.
exit(SelfTest.run())
#else
import Foundation

// The checks exist only in debug builds, where the library is built for
// testing; a release build of this target has nothing to run.
print("checks: build in debug (scripts/build-app.sh does)")
exit(2)
#endif
