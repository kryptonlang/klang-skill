# Objective-K With libobjk On KryptOS

libobjk is the Linux Objective-K runtime: arena-backed classes, objects,
methods, protocols, witness tables, retained/weak fields, text, cleanup, and
observers. It is **not** AppKit and does not draw anything. On KryptOS, Socam
or KapsuleUI owns windows and input; libobjk owns model/state objects behind
them.

Source paths:

- `libobjk/stdlib/objk_runtime.k` — runtime implementation
- `libobjk/stdlib/objk_runtime_macos.k` — platform-neutral alias for
  `k:objk_runtime`; the name is historical
- `libobjk/tests/test_objk_*.k` — twelve regression cases
- `libobjk/tests/check-linux.sh` — Linux x86_64/AArch64 test runner
- Installed in KryptOS: `/usr/local/krypton/stdlib/objk_runtime.k` (libobjk
  is staged over the bundled Krypton copy)
- Installed tests: `/usr/local/krypton/examples/libobjk/tests/`

`k:objk_runtime_macos` is an alias, not a macOS-only module. It imports
`k:objk_runtime` and has no Apple dependency. Do not infer AppKit from it.

## Toolchain

The runtime works with the Objective-K-enabled Linux toolchain. Version labels
are unreliable: the Linux driver has reported `2.4.4` while paired with a newer
frontend and ELF backend. Check the actual files and compile a probe.

KryptOS installs the runtime during image build from the tested libobjk tree.
If `objk object` declarations fail on an older image, use the explicit runtime
calls below; they exercise the same arena and dispatch code without compiler
syntax support.

## Arena Rules

```krypton
let runtime = okKRuntime(65536)
```

- Capacity is 64..1048576 bytes.
- Handles are virtual IDs, not memory offsets or pointers.
- Every handle belongs to exactly one arena. Never pass a handle to another
  arena.
- Keep the arena reachable for as long as any handle from it is used.
- Confine an arena to one thread, or serialize all access.
- Retains/releases are per object; fields may also retain (`doKOwn`) or hold
  weak references (`doKWeak`).
- Break strong cycles explicitly. A weak field resolves a released target to
  `0` on read.
- `doKRelease` is not `free`: it decrements, runs cleanup and field release at
  zero, then frees the arena blocks.

## Explicit Runtime Example

This form works without `objk` declaration syntax:

```krypton
import "k:objk_runtime"

func modelSetName(runtime, self, value) {
    doKText(runtime, self, "name", value)
    doKSet(runtime, self, "edits", okKGet(runtime, self, "edits") + 1)
    emit 0
}

func check(name, expected, actual) {
    if expected != actual {
        print("[FAIL] " + name + " expected=" + expected + " actual=" + actual)
        exit(1)
    }
    print("[PASS] " + name)
}

just run {
    let runtime = okKRuntime(65536)
    let klass = okKClass(runtime, "Model", 0)
    okKMethod(runtime, klass, "setName", 1, funcptr(modelSetName))
    doKRegister(runtime, klass)

    let model = okKNew(runtime, klass)
    doKText(runtime, model, "name", okKText(runtime, ""))
    doKSet(runtime, model, "edits", 0)

    let text = okKText(runtime, "Ada")
    okKSend1(runtime, model, "setName", text)
    doKReleaseText(runtime, text)

    check("name", "Ada", okKTextValue(runtime, okKGet(runtime, model, "name")))
    check("edits", 1, okKGet(runtime, model, "edits"))
    check("release", 0, doKRelease(runtime, model))
    check("dead", 0, okKRefCount(runtime, model))
}
```

Method callbacks always receive `(runtime, self, ...)`. `okKMethod` arity is
the number of arguments after `self`, capped at 2. Use `objkMethod` for arity
3..6, or `objk object` declarations.

## `objk` Declarations

The compiler can lower `objk protocol` and `objk object` declarations against
the implicit shared runtime (`__objkRuntime`). This is the tested form in
libobjk:

```krypton
objk
protocol Named {
    require label() -> text
}

objk object Focus conforms Named {
    method label() -> text = focusLabel
}

func focusLabel(runtime, self) {
    emit okKGet(runtime, self, "label")
}

just run {
    let object = okKNew(__objkRuntime, Focus)
    doKText(__objkRuntime, object, "label", okKText(__objkRuntime, "focus"))
    print(okKTextValue(__objkRuntime, okKSend(__objkRuntime, object, "label")))
    doKRelease(__objkRuntime, object)
}
```

Declarations use `method name(arg: type) -> type = functionName`. The runtime
callback must match the declared arity and types. `doKRegister` is performed
by the generated startup code; do not register the same class manually.

If the installed compiler rejects `objk` declarations, fall back to
`okKClass` / `okKMethod` / `objkMethod` and explicit `doKConform`.

## Runtime API

### Classes And Objects

| Call | Meaning |
| --- | --- |
| `okKClass(runtime, name, parent)` | Create a class; `parent` must be `0` or a registered class |
| `doKRegister(runtime, klass)` | Validate protocols/methods and make the class instantiable |
| `okKNew(runtime, klass)` | Allocate an instance; class must be registered |
| `okKClassName(runtime, klass)` | Class name |
| `okKObjectClass(runtime, object)` | Object's class handle |
| `okKIsA(runtime, object, klass)` | Class or ancestor check |
| `okKAlive(runtime, object)` / `okKRefCount` | Lifecycle queries |
| `doKRelease(runtime, object)` | Decrement; returns remaining count |

### Methods And Dispatch

| Call | Meaning |
| --- | --- |
| `okKMethod(runtime, klass, name, arity, fnPtr)` | Register a method, arity 0..2 |
| `objkMethod(runtime, klass, name, arity, fnPtr)` | Register a method, arity 0..6 |
| `okKObjectMethod(..., firstClass, secondClass, resultClass)` | Typed method signature |
| `okKTypedMethod(...)` | Typed method registration |
| `okKFindMethod(runtime, klass, name)` | Method record or 0 |
| `okKResponds(runtime, object, name)` | 1 if dispatchable |
| `okKSend` / `okKSend1` … `okKSend6` | Dispatch by selector |
| `okKSuper(runtime, object, definingClass, name)` | Superclass dispatch |
| `objkMsgSend` … `objkMsgSend6` | Shared-runtime dispatch used by bracket syntax |

Method selectors are arena text. Duplicate names on the same class fail.
Registration freezes the class; register methods before `doKRegister`.

### Protocols And Witnesses

| Call | Meaning |
| --- | --- |
| `okKProtocol(runtime, name, parent)` | Create protocol |
| `okKProtocolRequirement(runtime, protocol, name)` | Find a requirement |
| `doKRequireMethod(runtime, protocol, name, arity, firstClass, secondClass, resultClass)` | Add requirement, arity 0..2 |
| `doKRegisterProtocol(runtime, protocol)` | Assign witness slots |
| `doKConform(runtime, klass, protocol)` | Declare class conformance before registration |
| `doKRegister(runtime, klass)` | Build witness tables and validate required methods |
| `okKConforms(runtime, object, protocol)` | Runtime conformance check |
| `okKWitness*` / `okKSlotSend*` | Witness-table introspection/dispatch |

A class must implement every required method with matching arity and types
before `doKRegister`. Protocol parent slots are counted before child slots.

### Fields And Ownership

| Call | Policy | Use |
| --- | --- | --- |
| `doKSet(runtime, object, name, value)` | 0 plain | Integer or borrowed arena handle; no retain |
| `doKOwn(runtime, object, name, child)` | 1 owned | Retains the child; released with the owner |
| `doKWeak(runtime, object, name, target)` | 2 weak | Does not retain; reads `0` after target release |
| `doKText(runtime, object, name, text)` | 3 text | Retains an arena text handle |

`okKGet(runtime, object, name)` returns the stored integer or handle. For text,
wrap it with `okKTextValue(runtime, handle)`. `okKHas` checks field existence.

The **first write fixes the policy**. A field created with `doKSet` cannot
later be written with `doKText`; the runtime fails with
`text field needs doKText`. Choose `doKText` from the start for text.

`doKSet` rejects values outside approximately ±1e9. Do not use it for
arbitrary 64-bit pointers, native handles, or text handles. Use the matching
policy call.

Text:

```krypton
let t = okKText(runtime, "value")   // refcount 1
doKText(runtime, object, "name", t) // field retains
doKReleaseText(runtime, t)          // drop caller's reference
let current = okKTextValue(runtime, okKGet(runtime, object, "name"))
```

`okKRetainText`, `okKTextRefCount`, `okKTextEquals`, and `doKReleaseText`
manage text lifetimes. `doKReleaseText` frees at zero.

Objects:

```krypton
doKOwn(runtime, parent, "child", child)  // parent retains
doKWeak(runtime, parent, "peer", peer)   // no retain; 0 after release
doKRelease(runtime, child)               // drop caller's reference
```

`doKRelease` runs registered cleanup callbacks at zero, then releases owned
children and text, then frees fields and the object. Instance observers are
removed after cleanup; class observers remain on the class.

### Observers And Cleanup

| Call | Callback |
| --- | --- |
| `doKObserve(runtime, object, field, fnPtr)` / `okBind` | `(runtime, object, fieldText, oldValue, newValue)` |
| `doKClassObserve(runtime, klass, field, fnPtr)` | Same; class-wide, most-derived class first |
| `doKCleanup(runtime, klass, fnPtr)` | `(runtime, object)` during final release |

Instance observers fire before class observers. Firing is re-entrant: a
callback that writes another field triggers that field's observers. The
receiver and owned values stay alive for the notification.

Cancellable subscriptions (Phase 3) return opaque tokens:

| Call | Meaning |
| --- | --- |
| `okKSubscribe(runtime, object, field, fnPtr, context)` | Instance subscription token (context is a plain int; not passed to the callback) |
| `okKSubscribeOwnedContext(runtime, object, field, fnPtr, ctxObj)` | Retains `ctxObj`; released on cancel |
| `okKSubscribeClass(runtime, klass, field, fnPtr, context)` | Class-wide token |
| `doKCancelSubscription(runtime, token)` | Idempotent cancel (1 first time, 0 after); frees storage |
| `okKSubscriptionActive(runtime, token)` / `okKSubscriptionContext` | Queries |

Notification snapshots the active set first: subscribing during a callback
misses the in-flight write; cancelling another observer during a callback
prevents its pending delivery. Legacy `doKObserve` registrations still
count as subscriptions and are freed when the owner is released.

### Version, ABI, Capabilities, Threads (Phases 1, 4)

```krypton
okKVersion()                 // "2.5.0-alpha"
okKApiVersion()              // 1
okKAbiVersion()              // 1
okKRequireAbi(1)             // fail fast before dispatch on mismatch
okKHasCapability("attachments")  // + subscriptions/actions/arity6/
                                 //   shared-runtime/indexed-lookup/
                                 //   method-cache/selector-intern/...
okKBindThread(runtime, tag)  // first bind wins; okKCheckThread enforces it
okKLiveObjects(runtime)      // teardown accounting (+Subscriptions/Connections)
```

`okKRuntime` binds the shared runtime on first use; `objkSetRuntime(rt)` /
`okKUseRuntime(rt)` make an explicit arena the shared one, so compiler
declarations (`__objkRuntime`), `[Foo alloc]`, and bracket sends resolve to
the same arena as explicit sends (AArch64; see x86_64 note under Tests).

x86_64 frontend traps (both handled in the runtime source): literal
module-global constants read as 0 in the x86_64 seed frontend — constants
are accessor functions; and a `buf` handle compares `== ""` as true — never
compare handles to `""`. Do not reintroduce either pattern.

### Platform Attachments And Actions (Phases 2–3)

External platform values (Socam views/windows, KapsuleUI buffers) must never
go into `doKSet` (rejected outside ±1e9, and semantically wrong). Register
them in a rooted attachment registry and store the opaque token instead:

```krypton
let registry = okKAttachmentRegistry(64)       // 1..512 slots, max 8 live registries per process by id
okKBindRegistry(runtime, registry)
let tok = okKAttachBorrowed(registry, okKResourceControl(), resId, windowTag)
let tok2 = okKAttachOwned(registry, okKResourceView(), resId, disposerFn, windowTag)
okKResolveAttachment(registry, tok, okKResourceControl())  // fails: wrong kind/stale/other registry
doKAttach(runtime, model, "view", registry, tok)   // field policy 4; stale reads 0
doKInvalidateWindowAttachments(registry, windowTag) // external close: owned disposed exactly once
```

Tokens encode registry id × slot generation; freed slots bump generation so
stale tokens stay dead after reuse. Borrow pins (`okKBorrowAttachment` /
`doKReleaseAttachmentBorrow`) defer disposal while a callback holds the
resource. Resource kinds: `okKResourceView/Window/Session/Surface/Control/Menu/Custom`.

Actions connect weak targets to selectors with connection-time validation:

```krypton
let conn = okKConnectAction(runtime, target, "increment", 0, registry, srcTok)
okKDispatchAction(runtime, conn, sender, eventArg)  // pins target/sender/source; 0 = inert
doKDisconnectAction(runtime, conn)                  // safe inside the action itself
doKDisconnectWindowActions(runtime, registry, windowTag)
```

Socam's `objk_adapter.k` wraps these as `okSession*` (`okSessionConnect`,
`okSessionFire`, `okSessionClose`). A released target or invalidated source
makes dispatch return 0 and disconnects; sender objects are retained for
the duration of delivery.

### Performance Internals (Phase 6)

Handle lookup is O(1) (direct-mapped index in the arena tail), sealed-class
method resolution is cached, and `okKInternSelector(runtime, name)` interns
selectors in a bounded table (120). Counters: `okKIndexHits/Misses`,
`okKMethodCacheHits/Misses`; `doKClearMethodCache` resets the cache. String
selectors remain the public send API; interning is additive.

### Introspection

`okKField`, `okKHas`, `okKFindMethod`, `okKResponds`, `okKConforms`,
`okKIsA`, `okKClassName`, `okKObjectClass`, `okKRefCount`, `okKAlive`,
`okKWitness*`, and `okKSlot*` are available for debugging. Do not use them to
turn handles into text or to persist a handle across arenas.

## Tests

On Linux with the installed toolchain:

```sh
make check-linux KRYPTON_ROOT=/usr/local/krypton
```

In KryptOS:

```sh
bash /usr/local/krypton/examples/libobjk/tests/check-linux.sh /usr/local/krypton
```

The suite (17 cases) covers lifetime, weak/owned graphs, protocols, witness
dispatch, typed callbacks, text lifetime, observers, reuse/coalescing,
syntax, static types, contract/ABI/capabilities, attachments, cancellable
subscriptions, actions, and perf/index behavior. It builds in a disposable
copy of the toolchain because the driver may rewrite hosts in place, and it
wires three negative cases (wrong arity, wrong ABI, cross-thread access).

Verified: 17/17 on native AArch64 (seed→IR→`elf_host`). x86_64 under QEMU
user-mode: 12/17 — the shared-runtime/declaration cases fail in the x86_64
frontend/backend (they segfault identically with the pre-integration
runtime), so treat x86_64 declaration/bracket paths as a known compiler
limitation until fixed in Krypton; explicit-arena code paths work.

## Common Failures

| Error | Cause |
| --- | --- |
| `class not registered` | `okKNew` before `doKRegister` |
| `parent class not registered` | Parent passed to `okKClass` was not registered first |
| `class already registered` | Added a method/conformance after `doKRegister` |
| `duplicate method` | Same selector registered twice on one class |
| `unknown method: name` | Selector not registered or wrong class |
| `method argument count` | Dispatch arity differs from registration |
| `text field needs doKText` | Field first created with `doKSet`/`doKOwn` |
| `owned field needs doKOwn` | Field first created as owned, then written another way |
| `weak field needs doKWeak` | Field first created weak, then written another way |
| `object released` | Use after final release |
| `protocol missing method` | Conformance registered before the required method |
| `arena capacity out of range` | `okKRuntime` outside 64..1048576 |
| `incompatible Objective-K ABI: expected N got 1` | `okKRequireAbi` mismatch — rebuild against ABI 1 |
| `cross-thread runtime access denied` | Arena bound to another thread tag (`okKBindThread`) |
| `stale or detached attachment token` | Token detached/invalidated; check `okKAttachmentAlive` first |
| `wrong attachment resource kind` | `expectedKind` does not match the registered kind |
| `attachment token from different registry` | Token minted by another registry |
| `attachment field needs doKAttach` | Attachment field written via `doKSet`/`doKOwn`/`doKWeak`/`doKText` |
| `action target missing method: sel` | `okKConnectAction` selector absent on target class |
| `invalid runtime arena` / `invalid attachment registry` | Handle is not a libobjk arena/registry (check buf-vs-`""` comparisons) |

## Platform Boundary

- **KryptOS Linux:** `k:objk_runtime` is the model layer. Socam/KapsuleUI render
  and handle input. There is no `k:okui` on this path.
- **macOS:** Objective-K also has `k:okui`/`k:choc_macos`/AppKit. Those are
  documented in the `krypton` skill. Do not copy that UI code into KryptOS.
- **Windows:** not a libobjk parity target. Do not import macOS or libobjk
  assumptions into the Windows backend.

Handles are not portable across platforms or arenas. Rebuild and retest source
on the target image; a successful macOS driver test is not proof that the
KryptOS frontend, ELF host, and runtime agree.
