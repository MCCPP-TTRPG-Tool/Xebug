## Base class for a suggestion source.
##
## Synchronous libraries return bounded results from [method suggest]. Async
## libraries override [method is_async] and [method request_suggest], allocate a
## request id with [method allocate_request_id], and deliver results with
## [method notify_suggestions]. Cancelled requests are never forwarded.
class_name TextKitLibrary
extends RefCounted

## Emitted when an asynchronous request completes.
signal suggestions_ready(request_id: int, entries: Array[TextKitEntry])

## Stable library id.
var id: StringName = &""
## Human display name.
var display_name: String = ""
## Library version.
var version: int = 1

var _next_request_id: int = 1
var _cancelled: Dictionary[int, bool] = {}


## Returns synchronous suggestions for [param prefix].
func suggest(_prefix: String, _limit: int) -> Array[TextKitEntry]:
	var entries: Array[TextKitEntry] = []
	return entries


## Requests asynchronous suggestions.
##
## Returns a positive request id, or -1 when the library is synchronous or
## cannot serve the request. Async providers must override this and emit
## [signal suggestions_ready] after returning.
func request_suggest(_prefix: String, _limit: int) -> int:
	return -1


## Cancels an asynchronous request.
##
## Cancelling an unknown or completed request is harmless.
func cancel_request(request_id: int) -> void:
	_cancelled[request_id] = true


## Returns true when suggestions are delivered asynchronously.
func is_async() -> bool:
	return false


## Returns true when [param value] is an exact entry.
func has(_value: String) -> bool:
	return false


## Looks up an exact entry, or returns null.
func lookup(_value: String) -> TextKitEntry:
	return null


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	return errors


## Allocates a monotonically increasing request id for a subclass.
func allocate_request_id() -> int:
	var request_id: int = _next_request_id
	_next_request_id += 1
	_cancelled.erase(request_id)
	return request_id


## Returns true when [param request_id] was cancelled.
func is_cancelled(request_id: int) -> bool:
	return _cancelled.get(request_id, false)


## Emits asynchronous results unless [param request_id] was cancelled.
func notify_suggestions(request_id: int, entries: Array[TextKitEntry]) -> void:
	if is_cancelled(request_id):
		return
	suggestions_ready.emit(request_id, entries)
