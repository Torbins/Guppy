# SafeMM test allocator

`SafeMM.pas` and `SafeMMInstall.pas` are the SafeMM 0.6 sources from the local
Delphi development setup (`C:\dev\SafeMM`). The original authors and copyright
notices are preserved in `SafeMM.pas`. The XE2 port was published as
[CodeCentral item 28681](https://cc.embarcadero.com/item/28681). The local
source copy did not include a separate license file.

`tools/run-tests.ps1` builds the SafeMM configurations from these sources.
The pool queue holds up to 100,000 entries on Win32 and 10,000,000 on Win64.
SafeMM reserves address space for the queue and commits its pages as needed.
SafeMM precommits a 100 KiB emergency arena before it installs the Delphi
memory manager. On the first out-of-memory condition, including exhaustion of
the pool queue, it switches allocation to the arena and raises Delphi's
`EOutOfMemory`. The switch lasts for the rest of the process. Freeing emergency
blocks makes space available for reuse; if a request cannot fit, the RTL
raises `EOutOfMemory` again. Emergency blocks share pages and do not have
individual guard pages. Earlier allocations can still be freed or moved into
the arena by `ReallocMem`.

SafeMM writes the failure reason, pool queue occupancy, and applicable
allocation size or Win32 error directly to stderr, or to the debugger if
stderr is unavailable. Invalid allocator state still exits with code 125.
The test runner displays diagnostics for failed runs.
