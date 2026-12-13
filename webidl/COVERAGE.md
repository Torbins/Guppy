# WebIDL coverage inventory (PLAN Phase W)

Every `.webidl` file in `firefox/dom/webidl` @ `46b47ff` (849 files) is
classified here **exactly once**: either already imported (step 26), assigned
to a Phase W step in `docs/PLAN.md`, deferred, or excluded. W0 turns this
file into a machine-checked manifest; until then the check is the script in
`docs/PLAN.md` W0. `firefox/dom/chrome-webidl` (87 files) is excluded as a
whole: it is Gecko chrome/privileged API, not web-exposed.

Each W step imports its files **unmodified** (MPL-2.0 headers kept, `NOTICE`
updated), maps interfaces → Delphi types in `webidl/MAPPING.md`, and extends
`GpWebIdlConformanceTests` to the new interfaces (presence of every
web-exposed member; `[ChromeOnly]`/`[Func]`/`[Pref]`-gated Gecko-specific
members skipped per W0 rules). Behavior stays owned by the step named in
brackets.

## Imported (step 26)

The 72 files in `webidl/`: every `HTML*Element.webidl`, `HTMLMediaElement`,
`HTMLHyperlinkElementUtils`, `HTMLDocument`.

## W1 — DOM core nodes and collections [25, 26, 27]

```
AbstractRange Attr CDATASection CharacterData ChildNode Comment DOMException
DOMImplementation DOMStringList DOMStringMap DOMTokenList Document
DocumentFragment DocumentOrShadowRoot DocumentType Element HTMLAllCollection
HTMLCollection HTMLFormControlsCollection HTMLOptionsCollection
HyperlinkElementUtils MutationObserver NamedNodeMap Node NodeFilter
NodeIterator NodeList NonElementParentNode ParentNode ProcessingInstruction
QuotaExceededError RadioNodeList Range ShadowRoot StaticRange Text TreeWalker
XMLDocument
```

## W2 — DOM extensions: custom elements, ARIA, parsing, serialization [24, 26, 46]

```
ARIAMixin ARIANotifyMixin CaretPosition CustomElementRegistry DOMParser
ElementInternals FragmentDirective GeometryUtils LinkStyle
PopoverInvokerElement Sanitizer XMLSerializer
```

## W3 — Events [28]

```
AbortController AbortSignal AnimationEvent BeforeUnloadEvent CloseEvent
CommandEvent CompositionEvent ContentVisibilityAutoStateChangeEvent
CustomEvent DragEvent ErrorEvent Event EventHandler EventListener EventTarget
FocusEvent FormDataEvent HashChangeEvent InputEvent KeyEvent KeyboardEvent
MessageEvent MouseEvent PageRevealEvent PageSwapEvent PageTransitionEvent
PointerEvent PopStateEvent ProgressEvent PromiseRejectionEvent StorageEvent
SubmitEvent TextEvent ToggleEvent Touch TouchEvent TouchList TrackEvent
TransitionEvent UIEvent WheelEvent
```

## W4 — CSSOM and fonts [29, 30, 32, 34, 38.d]

```
CSS CSSConditionRule CSSContainerRule CSSCustomMediaRule CSSFontFaceRule
CSSFontFeatureValuesRule CSSFontPaletteValuesRule CSSGroupingRule
CSSImportRule CSSKeyframeRule CSSKeyframesRule CSSLayerBlockRule
CSSLayerStatementRule CSSMarginRule CSSMediaRule CSSNamespaceRule
CSSNestedDeclarations CSSPageRule CSSPositionTryRule CSSPropertyRule
CSSPseudoElement CSSRule CSSRuleList CSSScopeRule CSSStartingStyleRule
CSSStyleDeclaration CSSStyleRule CSSStyleSheet CSSSupportsRule
CSSViewTransitionRule FontFace FontFaceSet FontFaceSetLoadEvent
FontFaceSource MediaList MediaQueryList MediaQueryListEvent StyleSheet
StyleSheetList
```

## W5 — CSS Typed OM [33.b, 33.c]

```
CSSColor CSSColorValue CSSHSL CSSHWB CSSImageValue CSSKeywordValue CSSLCH
CSSLab CSSMathClamp CSSMathInvert CSSMathMax CSSMathMin CSSMathNegate
CSSMathProduct CSSMathSum CSSMathValue CSSMatrixComponent CSSNumericArray
CSSNumericValue CSSOKLCH CSSOKLab CSSPerspective CSSRGB CSSRotate CSSScale
CSSSkew CSSSkewX CSSSkewY CSSStyleValue CSSTransformComponent
CSSTransformValue CSSTranslate CSSUnitValue CSSUnparsedValue
CSSVariableReferenceValue StylePropertyMap StylePropertyMapReadOnly
```

## W6 — Geometry, viewport, observers [14.d, 52]

```
BarProp DOMMatrix DOMPoint DOMQuad DOMRect DOMRectList IntersectionObserver
ResizeObserver Screen ScreenOrientation VisualViewport
```

## W7 — Window, navigation, global scope [45, 46, 49]

```
AnimationFrameProvider CloseWatcher Console External FinalizationRegistry
Function History IdleDeadline IterableIterator Location MimeType
MimeTypeArray NavigateEvent Navigation NavigationActivation
NavigationCurrentEntryChangeEvent NavigationDestination
NavigationHistoryEntry NavigationPrecommitController NavigationTransition
Navigator Plugin PluginArray Promise ReferrerPolicy Storage
TaskPriorityChangeEvent UserActivation WebTaskScheduling Window
WindowOrWorkerGlobalScope
```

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

## W15 — SVG and MathML DOM [23.f, 37.j]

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

Never imported: not part of the web platform GeckoPas implements.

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
