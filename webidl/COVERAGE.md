# WebIDL coverage inventory (PLAN Phase W)

Every `.webidl` file in `firefox/dom/webidl` @ `46b47ff` (849 files) is
classified here **exactly once**: either imported, assigned to a Phase W step
in `docs/PLAN.md`, deferred, or excluded. `firefox/dom/chrome-webidl`
(87 files) is excluded as a whole: it is Gecko chrome/privileged API, not
web-exposed.

## Manifest format (W0, machine-checked)

This file is the manifest read by `GpWebIdlConformanceTests` (reader:
`tests/WebPlatform/Gp.Conformance.WebIdl.pas`). Only names inside ```
blocks count, and only under the headings `## Imported`, `## W<n> …`,
`## Deferred …`, `## Excluded …` and `## Type map`. The test fails when:

- a name is classified twice, or a code block sits under another heading;
- the `Imported` list differs from the `.webidl` files present in `webidl/`;
- `firefox/dom/webidl` is present and a file there is unclassified, or a
  name here has no upstream file (skipped with a `SKIP` line when the
  optional `firefox/` submodule is absent);
- an imported file does not parse, an imported interface has no Delphi
  type, or a web-exposed attribute/operation of it (own, partial, or from an
  imported `includes` mixin) is missing from that type's RTTI.

Delphi type = `TGp` + interface name unless the `Type map` says otherwise.
Constants, iterable/maplike/setlike declarations and constructors are parsed
but not RTTI-checkable (Delphi RTTI has no class constants); dictionaries,
enums, callbacks and typedefs are checked only once the `Type map` maps them
(from W1 on). `includes` of a mixin whose file is not imported yet is
printed as a staged include, not a failure — it is owned by that mixin's W
step.

**Gecko-specific members are skipped** (not required), by this rule list
(`GpIdlIsGeckoSpecific`): `[ChromeOnly]`; `[Func="…"]` whose value contains
`Chrome`, `Privilege`, `SystemPrincipal`, `IsSystem`, `Test`, `Extension`,
`Fuzzing`, `Debugger`, `L10n`, `Glean`, `AddonManager`, `InferenceProcess`,
`CallerIsTrusted`, `WebCompatAddon` or `PDFJS`; `[Pref="…"]` containing
`test`; members whose name starts with `moz`/`Moz` or `onmoz` (Firefox
vendor-prefixed, not in any standard — W1/W3 decision; spec-defined
`webkit*`/`onwebkit*` aliases stay required). Other `[Func]`/`[Pref]` gates are web features behind a Gecko switch
and stay required. A skipped member that the Delphi type nevertheless has is
allowed (the reverse check uses the unfiltered list).

Each W step imports its files **unmodified** (MPL-2.0 headers kept, `NOTICE`
updated), moves their names into `Imported`, maps interfaces → Delphi types
in `webidl/MAPPING.md` (and the `Type map` when the name is not `TGp` +
interface), and the test then covers them. Behavior stays owned by the step
named in brackets.

## Imported (steps 26, W1, W2, W3, W4, W5, W6, W7)

```
HTMLAnchorElement HTMLAreaElement HTMLAudioElement HTMLBRElement
HTMLBaseElement HTMLBodyElement HTMLButtonElement HTMLCanvasElement
HTMLDListElement HTMLDataElement HTMLDataListElement HTMLDetailsElement
HTMLDialogElement HTMLDirectoryElement HTMLDivElement HTMLDocument
HTMLElement HTMLEmbedElement HTMLFieldSetElement HTMLFontElement
HTMLFormElement HTMLFrameElement HTMLFrameSetElement HTMLHRElement
HTMLHeadElement HTMLHeadingElement HTMLHtmlElement
HTMLHyperlinkElementUtils HTMLIFrameElement HTMLImageElement
HTMLInputElement HTMLLIElement HTMLLabelElement HTMLLegendElement
HTMLLinkElement HTMLMapElement HTMLMarqueeElement HTMLMediaElement
HTMLMenuElement HTMLMetaElement HTMLMeterElement HTMLModElement
HTMLOListElement HTMLObjectElement HTMLOptGroupElement HTMLOptionElement
HTMLOutputElement HTMLParagraphElement HTMLParamElement HTMLPictureElement
HTMLPreElement HTMLProgressElement HTMLQuoteElement HTMLScriptElement
HTMLSelectElement HTMLSelectedContentElement HTMLSlotElement
HTMLSourceElement HTMLSpanElement HTMLStyleElement HTMLTableCaptionElement
HTMLTableCellElement HTMLTableColElement HTMLTableElement
HTMLTableRowElement HTMLTableSectionElement HTMLTemplateElement
HTMLTextAreaElement HTMLTimeElement HTMLTitleElement HTMLTrackElement
HTMLUListElement HTMLVideoElement
AbstractRange Attr AnimationFrameProvider BarProp CDATASection CharacterData
ChildNode CloseWatcher Comment Console DOMException DOMImplementation
DOMMatrix DOMPoint DOMQuad DOMRect DOMRectList DOMStringList DOMStringMap
DOMTokenList Document DocumentFragment DocumentOrShadowRoot DocumentType
Element Event External Function History IdleDeadline Location MimeType
MimeTypeArray Navigation NavigationActivation NavigationCurrentEntryChangeEvent
NavigationDestination NavigationHistoryEntry NavigateEvent NavigationPrecommitController
NavigationTransition Navigator QuotaExceededError RadioNodeList Range
ShadowRoot StaticRange Text HTMLAllCollection HTMLCollection
HTMLFormControlsCollection HTMLOptionsCollection HyperlinkElementUtils
IntersectionObserver IterableIterator MutationObserver ResizeObserver NamedNodeMap Node NodeFilter
NodeIterator NodeList NonElementParentNode ParentNode TreeWalker
ProcessingInstruction Plugin PluginArray Promise PromiseRejectionEvent
ReferrerPolicy Storage StorageEvent SubmitEvent TaskPriorityChangeEvent TextEvent ToggleEvent Touch TouchEvent TouchList TrackEvent TransitionEvent UIEvent UserActivation WheelEvent WebTaskScheduling
Window WindowOrWorkerGlobalScope Screen ScreenOrientation VisualViewport XMLDocument
ARIAMixin ARIANotifyMixin CaretPosition CustomElementRegistry DOMParser
ElementInternals FragmentDirective GeometryUtils LinkStyle
PopoverInvokerElement Sanitizer XMLSerializer
AbortController AbortSignal AnimationEvent BeforeUnloadEvent CloseEvent
CommandEvent CompositionEvent ContentVisibilityAutoStateChangeEvent
CustomEvent DragEvent ErrorEvent EventHandler EventListener
EventTarget FocusEvent FormDataEvent HashChangeEvent InputEvent KeyEvent
KeyboardEvent MessageEvent MouseEvent PageRevealEvent PageSwapEvent
PageTransitionEvent PointerEvent PopStateEvent ProgressEvent
CSS CSSConditionRule CSSContainerRule CSSCustomMediaRule CSSFontFaceRule
CSSFontFeatureValuesRule CSSFontPaletteValuesRule CSSGroupingRule
CSSImportRule CSSKeyframeRule CSSKeyframesRule CSSLayerBlockRule
CSSLayerStatementRule CSSMarginRule CSSMediaRule CSSNamespaceRule
CSSNestedDeclarations CSSPageRule CSSPositionTryRule CSSPropertyRule
CSSPseudoElement CSSRule CSSRuleList CSSScopeRule CSSStartingStyleRule
CSSStyleDeclaration CSSStyleRule CSSStyleSheet CSSSupportsRule
CSSViewTransitionRule FontFace FontFaceSet FontFaceSetLoadEvent FinalizationRegistry
FontFaceSource MediaList MediaQueryList MediaQueryListEvent StyleSheet
StyleSheetList CSSColor CSSColorValue CSSHSL CSSHWB CSSImageValue
CSSKeywordValue CSSLCH CSSLab CSSMathClamp CSSMathInvert CSSMathMax
CSSMathMin CSSMathNegate CSSMathProduct CSSMathSum CSSMathValue
CSSMatrixComponent CSSNumericArray CSSNumericValue CSSOKLCH CSSOKLab
CSSPerspective CSSRGB CSSRotate CSSScale CSSSkew CSSSkewX CSSSkewY
CSSStyleValue CSSTransformComponent CSSTransformValue CSSTranslate
CSSUnitValue CSSUnparsedValue CSSVariableReferenceValue StylePropertyMap StylePropertyMapReadOnly
```

## Type map

WebIDL definition → Delphi type, where it is not `TGp` + name.

```
HTMLElement TGpElement
HTMLDocument TGpDocument
HTMLTemplateElement TGpTemplateElement
CDATASection TGpCData
NodeList TGpChildNodes
Exception -
StyleSheet TGpCssStyleSheet
StyleSheetList TGpStyleSheetList
CSSRuleList TGpCssomRuleList
CSSGroupingRule TGpCssAtRule
CSSConditionRule TGpCssAtRule
CSSMediaRule TGpCssAtRule
CSSSupportsRule TGpCssAtRule
CSSContainerRule TGpCssAtRule
CSSScopeRule TGpCssAtRule
CSSStartingStyleRule TGpCssAtRule
CSSLayerBlockRule TGpCssAtRule
CSSLayerStatementRule TGpCssAtRule
CSSImportRule TGpCssAtRule
CSSFontFaceRule TGpCssAtRule
CSSFontFeatureValuesRule TGpCssAtRule
CSSFontPaletteValuesRule TGpCssAtRule
CSSKeyframesRule TGpCssAtRule
CSSMarginRule TGpCssAtRule
CSSNamespaceRule TGpCssAtRule
CSSPageRule TGpCssAtRule
CSSPositionTryRule TGpCssAtRule
CSSPropertyRule TGpCssAtRule
CSSCustomMediaRule TGpCssAtRule
CSSViewTransitionRule TGpCssAtRule
CSSKeyframeRule TGpCssStyleRule
CSSNestedDeclarations TGpCssStyleRule
MediaQueryList TGpCssMediaQueryList
FontFace TGpCssFontFace
FontFaceSet TGpCssFontFaceSet
FontFaceSetIterator TGpCssFontFaceSetIterator
FontFaceSetLoadEvent TGpCssFontFaceSetLoadEvent
FontFaceDescriptors TGpCssFontFaceDescriptors
FontFaceSetIteratorResult TGpCssFontFaceSetIteratorResult
FontFaceSetLoadEventInit TGpFontFaceSetLoadEventInit
MediaQueryListEventInit TGpMediaQueryListEventInit
PropertyDefinition TGpPropertyDefinition
CSSStyleSheetInit TGpCssStyleSheetInit
CSSContainerCondition TGpCssContainerCondition
CSS TGpCssGlobal
```

`-` means intentionally no Delphi type. `Exception` (in `DOMException.webidl`)
is Gecko's legacy `[LegacyNoInterfaceObject]` XPConnect exception, not part
of any web standard; the standard `DOMException` is `TGpDOMException`.

## W1 — DOM core nodes and collections [25, 26, 27]

Imported in W1 (2026-12-13); its names are in the Imported list.

## W2 — DOM extensions: custom elements, ARIA, parsing, serialization [24, 26, 46]

Imported in W2 (2026-12-13); its names are in the Imported list.

## W3 — Events [28]

Imported in W3 (2026-12-13); its names are in the Imported list.

## W4 — CSSOM and fonts [29, 30, 32, 34, 38.d]

Imported in W4 (2026-12-16); its names are in the Imported list.

## W5 — CSS Typed OM [33.b, 33.c]

Imported in W5 (2026-12-16); its names are in the Imported list.

## W6 — Geometry, viewport, observers [14.d, 52]

Imported in W6 (2026-12-16); its names are in the Imported list.

## W7 — Window, navigation, global scope [45, 46, 49]

Imported in W7 (2026-12-16); its names are in the Imported list.

## W8 — Performance timeline [58]

```
PaintTimingMixin Performance PerformanceContainerTiming PerformanceEntry
PerformanceEventTiming PerformanceLargestContentfulPaint PerformanceMark
PerformanceMeasure PerformanceNavigation PerformanceNavigationTiming
PerformanceObserver PerformanceObserverEntryList PerformancePaintTiming
PerformanceResourceTiming PerformanceServerTiming PerformanceTiming
```

## W9 — Encoding, URL, binary data, crypto [8, 16, 46, 57]

```
Blob BufferSource Crypto File FileList FileReader FileReaderSync FormData
KeyAlgorithm SubtleCrypto TextDecoder TextEncoder URL URLPattern
URLSearchParams
```

## W10 — Fetch and streams [17, 18, 46]

```
CompressionStream DecompressionStream Fetch GenericTransformStream Headers
QueuingStrategy ReadableByteStreamController ReadableStream
ReadableStreamBYOBReader ReadableStreamBYOBRequest
ReadableStreamDefaultController ReadableStreamDefaultReader Request Response
TextDecoderStream TextEncoderStream TransformStream
TransformStreamDefaultController Transformer UnderlyingSink UnderlyingSource
WritableStream WritableStreamDefaultController WritableStreamDefaultWriter
```

## W11 — XHR, WebSocket, EventSource, messaging [17, 46]

```
BroadcastChannel EventSource MessageChannel MessagePort WebSocket
XMLHttpRequest XMLHttpRequestEventTarget XMLHttpRequestUpload
```

## W12 — Web Animations, transitions, view transitions [35]

```
Animatable Animation AnimationEffect AnimationPlaybackEvent
AnimationTimeline BaseKeyframeTypes CSSAnimation CSSTransition
DocumentTimeline KeyframeAnimationOptions KeyframeEffect ScrollTimeline
TimelineRangeOffset ViewTimeline ViewTransition
```

## W13 — Forms, editing, selection, clipboard, drag-drop [39.e, 51]

```
AutocompleteInfo CharacterBoundsUpdateEvent Clipboard ClipboardEvent
DataTransfer DataTransferItem DataTransferItemList EditContext Highlight
HighlightRegistry Selection TextFormat TextFormatUpdateEvent TextUpdateEvent
ValidityState
```

## W14 — Canvas and images [39.c, 40]

```
CanvasRenderingContext2D ImageBitmap ImageBitmapRenderingContext ImageData
ImageDecoder OffscreenCanvas OffscreenCanvasRenderingContext2D
```

## W15 — SVG and MathML DOM [23.f, 37.j, 37.k]

37.j.5 establishes the SVG element factory and JS prototype hierarchy used by
inline SVG, namespace creation, and cloning. `GpJs46Tests` covers
`ownerSVGElement`, `viewportElement`, and live `SVGAnimatedString` reflection
for `className` and URI-reference `href`. 37.k adds the namespace-aware
`TGpMathMLElement` factory and the JS `MathMLElement` prototype (also covered by
`GpJs46Tests`). The full interfaces, including the MathML-specific members and
`MathMLAnchorElement`, remain assigned to W15.

```
MathMLAnchorElement MathMLElement SVGAElement SVGAngle SVGAnimateElement
SVGAnimateMotionElement SVGAnimateTransformElement SVGAnimatedAngle
SVGAnimatedBoolean SVGAnimatedEnumeration SVGAnimatedInteger
SVGAnimatedLength SVGAnimatedLengthList SVGAnimatedNumber
SVGAnimatedNumberList SVGAnimatedPoints SVGAnimatedPreserveAspectRatio
SVGAnimatedRect SVGAnimatedString SVGAnimatedTransformList
SVGAnimationElement SVGCircleElement SVGClipPathElement
SVGComponentTransferFunctionElement SVGDefsElement SVGDescElement SVGElement
SVGEllipseElement SVGFEBlendElement SVGFEColorMatrixElement
SVGFEComponentTransferElement SVGFECompositeElement
SVGFEConvolveMatrixElement SVGFEDiffuseLightingElement
SVGFEDisplacementMapElement SVGFEDistantLightElement SVGFEDropShadowElement
SVGFEFloodElement SVGFEFuncAElement SVGFEFuncBElement SVGFEFuncGElement
SVGFEFuncRElement SVGFEGaussianBlurElement SVGFEImageElement
SVGFEMergeElement SVGFEMergeNodeElement SVGFEMorphologyElement
SVGFEOffsetElement SVGFEPointLightElement SVGFESpecularLightingElement
SVGFESpotLightElement SVGFETileElement SVGFETurbulenceElement
SVGFilterElement SVGFilterPrimitiveStandardAttributes SVGFitToViewBox
SVGForeignObjectElement SVGGElement SVGGeometryElement SVGGradientElement
SVGGraphicsElement SVGImageElement SVGLength SVGLengthList SVGLineElement
SVGLinearGradientElement SVGMPathElement SVGMarkerElement SVGMaskElement
SVGMatrix SVGMetadataElement SVGNumber SVGNumberList SVGPathElement
SVGPatternElement SVGPoint SVGPointList SVGPolygonElement SVGPolylineElement
SVGPreserveAspectRatio SVGRadialGradientElement SVGRect SVGRectElement
SVGSVGElement SVGScriptElement SVGSetElement SVGStopElement SVGStringList
SVGStyleElement SVGSwitchElement SVGSymbolElement SVGTSpanElement SVGTests
SVGTextContentElement SVGTextElement SVGTextPathElement
SVGTextPositioningElement SVGTitleElement SVGTransform SVGTransformList
SVGURIReference SVGUnitTypes SVGUseElement SVGViewElement SVGZoomAndPan
TimeEvent
```

## W16 — Media element support, text tracks, MSE, picture-in-picture [26 media staging]

```
AudioTrack AudioTrackList DocumentPictureInPicture
DocumentPictureInPictureEvent MediaCapabilities MediaError MediaSession
MediaSource PictureInPictureEvent PictureInPictureWindow SourceBuffer
SourceBufferList TextTrack TextTrackCue TextTrackCueList TextTrackList
TimeRanges VTTCue VTTRegion VideoPlaybackQuality VideoTrack VideoTrackList
```

## W17 — Security, permissions, reporting [57]

```
CSPDictionaries CSPReport PermissionStatus Permissions PermissionsPolicy
Reporting SecurityPolicyViolationEvent TrustedTypes
```

## W18 — Workers, worklets, storage, offline, service workers (optional) [45, 49]

```
AbstractWorker Cache CacheStorage Client Clients CookieChangeEvent
CookieStore CookieStoreManager DedicatedWorkerGlobalScope Directory
ExtendableCookieChangeEvent ExtendableEvent ExtendableMessageEvent
FetchEvent FileMode FileSystem FileSystemDirectoryEntry
FileSystemDirectoryHandle FileSystemDirectoryIterator
FileSystemDirectoryReader FileSystemEntry FileSystemFileEntry
FileSystemFileHandle FileSystemHandle FileSystemSyncAccessHandle
FileSystemWritableFileStream IDBCursor IDBDatabase IDBFactory IDBIndex
IDBKeyRange IDBObjectStore IDBOpenDBRequest IDBRecord IDBRequest
IDBTransaction IDBVersionChangeEvent Lock LockManager
NavigationPreloadManager Notification NotificationEvent
PaintWorkletGlobalScope PushEvent PushManager PushMessageData
PushSubscription PushSubscriptionChangeEvent PushSubscriptionOptions
ServiceWorker ServiceWorkerContainer ServiceWorkerGlobalScope
ServiceWorkerRegistration SharedWorker SharedWorkerGlobalScope
StorageManager Worker
WorkerGlobalScope WorkerLocation WorkerNavigator Worklet WorkletGlobalScope
WorkletPerformance
```

## Deferred — web-exposed but outside the current product scope

No W step. Revisit only via an ADR that adds a step (each needs an OS sink or
a large subsystem first).

Member-level deferrals on otherwise imported interfaces (behavior deferred;
presence remains owned by the importing W step; tracked as PLAN staged-register
rows SR-11/SR-16/SR-59): `hidden=until-found` reveal behavior,
AOM `ariaNotify`/`getAccessibleNode`, container scroll-state queries,
paged-media (`@page`) layout, and the bare-deferred Navigator/External members
(`share`, `canShare`, `sendBeacon`, `registerProtocolHandler`, `vibrate`,
`getAutoplayPolicy`, External search providers). JS intrinsics with no WebIDL
file (Intl beyond en-US basics) are deferred likewise (PLAN SR-47).

Web Audio:

```
AnalyserNode AudioBuffer AudioBufferSourceNode AudioContext
AudioDestinationNode AudioListener AudioNode AudioParam AudioParamDescriptor
AudioParamMap AudioProcessingEvent AudioScheduledSourceNode AudioSession
AudioWorklet AudioWorkletGlobalScope AudioWorkletNode AudioWorkletProcessor
BaseAudioContext BiquadFilterNode ChannelMergerNode ChannelSplitterNode
ConstantSourceNode ConvolverNode DelayNode DynamicsCompressorNode GainNode
IIRFilterNode MediaElementAudioSourceNode MediaStreamAudioDestinationNode
MediaStreamAudioSourceNode MediaStreamTrackAudioSourceNode
OfflineAudioCompletionEvent OfflineAudioContext OscillatorNode PannerNode
PeriodicWave ScriptProcessorNode StereoPannerNode WaveShaperNode
```

WebCodecs, media capture, WebRTC, EME:

```
AudioData AudioDecoder AudioEncoder BlobEvent CanvasCaptureMediaStream
EncodedAudioChunk EncodedVideoChunk ImageCapture ImageCaptureErrorEvent
KeyIdsInitData MediaDeviceInfo MediaDevices MediaEncryptedEvent
MediaKeyMessageEvent MediaKeySession MediaKeyStatusMap MediaKeySystemAccess
MediaKeys MediaRecorder MediaRecorderErrorEvent MediaStream MediaStreamEvent
MediaStreamTrack MediaStreamTrackEvent MediaTrackCapabilities
MediaTrackSettings MediaTrackSupportedConstraints RTCCertificate
RTCConfiguration RTCDTMFSender RTCDTMFToneChangeEvent RTCDataChannel
RTCDataChannelEvent RTCDtlsTransport RTCEncodedAudioFrame
RTCEncodedFrameMetadata RTCEncodedVideoFrame RTCError RTCErrorEvent
RTCIceCandidate RTCIceCandidatePair RTCIceTransport RTCIdentityAssertion
RTCIdentityProvider RTCPeerConnection RTCPeerConnectionIceErrorEvent
RTCPeerConnectionIceEvent RTCRtpCapabilities RTCRtpParameters
RTCRtpReceiver RTCRtpScriptTransform RTCRtpScriptTransformer RTCRtpSender
RTCRtpSources RTCRtpTransceiver RTCSctpTransport RTCSessionDescription
RTCStatsReport RTCTrackEvent RTCTransformEvent VideoColorSpace VideoDecoder
VideoEncoder VideoFrame
```

GPU, XR, devices, sensors:

```
BatteryManager DeviceMotionEvent DeviceOrientationEvent GPUUncapturedErrorEvent
Gamepad GamepadAxisMoveEvent GamepadButtonEvent GamepadEvent
GamepadHapticActuator GamepadLightIndicator GamepadPose GamepadTouch
Geolocation GeolocationCoordinates GeolocationPosition
GeolocationPositionError MIDIAccess MIDIConnectionEvent MIDIInput
MIDIInputMap MIDIMessageEvent MIDIOptions MIDIOutput MIDIOutputMap MIDIPort
NetworkInformation Serial SerialPort VRDisplay VRDisplayEvent WakeLock
WakeLockSentinel WebGL2RenderingContext WebGLContextEvent
WebGLRenderingContext WebGPU WebXR XRInputSourceEvent
XRInputSourcesChangeEvent XRReferenceSpaceEvent XRSessionEvent
```

Speech, payments, credentials, transport, XPath/XSLT, experimental:

```
AccessibleNode BasicCardPayment CredentialManagement DigitalCredential
IdentityCredential LoginStatus MLS MerchantValidationEvent ModelContext
PaymentAddress PaymentMethodChangeEvent PaymentRequest
PaymentRequestUpdateEvent PaymentResponse SpeechGrammar SpeechGrammarList
SpeechRecognition SpeechRecognitionAlternative SpeechRecognitionErrorEvent
SpeechRecognitionEvent SpeechRecognitionPhrase SpeechRecognitionResult
SpeechRecognitionResultList SpeechSynthesis SpeechSynthesisErrorEvent
SpeechSynthesisEvent SpeechSynthesisUtterance SpeechSynthesisVoice
WebAuthentication WebTransport WebTransportDatagramDuplexStream
WebTransportDatagramsWritable WebTransportError WebTransportSendGroup
WebTransportSendReceiveStream XPathEvaluator XPathExpression
XPathNSResolver XPathResult XSLTProcessor
```

## Excluded — Gecko-internal, chrome-only, test-only, legacy Mozilla

Never imported: not part of the web platform Guppy implements.

```
APZTestData AddonEvent AddonManager AnonymousContent AppInfo
CSSMozDocumentRule CancelContentJSOptions CaretStateChangedEvent
CheckerboardReportService CreateOfferRequest CycleCollectorUnlinkTester
DOMLocalization DecoderDoctorNotification DeviceLightEvent ExtensionAlarms
ExtensionBrowser ExtensionBrowserSettings
ExtensionBrowserSettingsColorManagement ExtensionDns ExtensionEventManager
ExtensionMockAPI ExtensionPort ExtensionProxy ExtensionPublicSuffix
ExtensionRuntime ExtensionScripting ExtensionSetting ExtensionTest
FailedCertSecurityInfo FetchObserver FrameCrashedEvent FuzzingFunctions
GamepadServiceTest GetUserMediaRequest Glean GleanMetrics GleanPings
ImageDocument IntlUtils LlamaRunner Localization MediaDebugInfo
MediaKeyError MediaKeysRequestStatus MediaStreamError MouseScrollEvent
MozFrameLoaderOwner NetErrorInfo NetworkOptions NotifyPaintEvent Nyx ONNX
PaintRequest PaintRequestList PeerConnectionImpl PeerConnectionObserver
PeerConnectionObserverEnums PerformanceEntryEvent PopupBlockedEvent
PositionStateEvent ScrollAreaEvent SimpleGestureEvent SocketCommon
StreamFilter StreamFilterDataEvent StructuredCloneTester TCPServerSocket
TCPServerSocketEvent TCPSocket TCPSocketErrorEvent TCPSocketEvent
TestFunctions TestInterfaceJS TestInterfaceJSDictionaries
TestInterfaceJSMaplikeSetlikeIterable TestInterfaceObservableArray
TestUtils TextClause UDPMessageEvent UDPSocket UserProximityEvent
VRServiceTest WorkerDebuggerGlobalScope WorkerTestUtils
```
