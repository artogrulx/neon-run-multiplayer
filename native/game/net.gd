extends Node
# One connection to a server, kept open. Requests wait their turn and each gets an answer:
# done(status, data), where status 0 means the server could not be reached.

var base := ""
var _client := HTTPClient.new()
var _host := ""
var _port := 443
var _tls := true
var _queue: Array = []
var _job = null  # the request being worked on
var _sent := false
var _body := PackedByteArray()

# https anywhere; plain http only for this computer or the home network (the web game's rule).
static func address_ok(url: String) -> bool:
	var re := RegEx.create_from_string("^(https?)://([A-Za-z0-9.\\-]+|\\[::1\\])(:[0-9]{1,5})?/?$")
	var m := re.search(url.strip_edges())
	if m == null:
		return false
	if m.get_string(1) == "https":
		return true
	var local := RegEx.create_from_string("^(localhost|127\\.0\\.0\\.1|\\[::1\\]|192\\.168\\.\\d+\\.\\d+|10\\.\\d+\\.\\d+\\.\\d+|172\\.(1[6-9]|2\\d|3[01])\\.\\d+\\.\\d+)$")
	return local.search(m.get_string(2)) != null

func set_base(url: String) -> void:
	url = url.strip_edges().rstrip("/")
	if url == base:
		return
	base = url
	_tls = url.begins_with("https://")
	var rest := url.get_slice("://", 1)
	_port = 443 if _tls else 80
	if rest.begins_with("[::1]"):
		_host = "::1"
		if rest.contains("]:"):
			_port = int(rest.get_slice("]:", 1))
	elif rest.contains(":"):
		_host = rest.get_slice(":", 0)
		_port = int(rest.get_slice(":", 1))
	else:
		_host = rest
	_client.close()

# body: a Dictionary is sent as JSON with POST, null asks with GET.
func send(path: String, body: Variant, seconds: float, done: Callable, headers := PackedStringArray()) -> void:
	_queue.append({"path": path, "body": body, "seconds": seconds, "done": done, "headers": headers, "deadline": 0, "retried": false})

func clear() -> void:
	_queue.clear()
	_job = null
	_client.close()

func _finish(status: int, data: Variant) -> void:
	var job = _job
	_job = null
	_sent = false
	if job != null and job.done.is_valid():
		job.done.call(status, data)

# The server may have closed a resting connection: try once more on a fresh one.
func _broken() -> void:
	_client.close()
	if _job != null and not _job.retried:
		_job.retried = true
		_sent = false
		return
	_finish(0, null)

func _process(_dt: float) -> void:
	step()

func step() -> void:
	if _job == null:
		if _queue.is_empty():
			if _client.get_status() == HTTPClient.STATUS_CONNECTED:
				_client.poll()
			return
		_job = _queue.pop_front()
		_job.deadline = Time.get_ticks_msec() + int(_job.seconds * 1000)
		_sent = false
	if Time.get_ticks_msec() > _job.deadline:
		_client.close()
		_finish(0, null)
		return
	_client.poll()
	match _client.get_status():
		HTTPClient.STATUS_DISCONNECTED:
			if _client.connect_to_host(_host, _port, TLSOptions.client() if _tls else null) != OK:
				_finish(0, null)
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING:
			pass
		HTTPClient.STATUS_CONNECTED:
			if not _sent:
				var head := PackedStringArray(_job.headers)
				var err: int
				_body = PackedByteArray()
				if _job.body == null:
					err = _client.request(HTTPClient.METHOD_GET, _job.path, head)
				else:
					head.append("Content-Type: application/json")
					err = _client.request(HTTPClient.METHOD_POST, _job.path, head, JSON.stringify(_job.body))
				if err != OK:
					_broken()
				else:
					_sent = true
			elif _client.has_response():
				_answer()
			else:
				_broken()
		HTTPClient.STATUS_BODY:
			var part := _client.read_response_body_chunk()
			while not part.is_empty():
				_body.append_array(part)
				if _body.size() > 2000000:  # no answer of ours is ever this big
					_client.close()
					_finish(0, null)
					return
				_client.poll()
				if _client.get_status() != HTTPClient.STATUS_BODY:
					break
				part = _client.read_response_body_chunk()
			if _client.get_status() != HTTPClient.STATUS_BODY:
				_answer()
		_:
			_broken()

func _answer() -> void:
	var code := _client.get_response_code()
	var data = JSON.parse_string(_body.get_string_from_utf8()) if not _body.is_empty() else null
	_finish(code, data)
