"""Tests for the cabinet REST API the app talks to."""

import http.client
import json


def _request(server, method, path, body=None, authorization=None):
    conn = http.client.HTTPConnection("127.0.0.1", server.server_address[1])
    headers = {}
    if authorization:
        headers["Authorization"] = authorization
    if body is not None:
        body = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    conn.request(method, path, body=body, headers=headers)
    response = conn.getresponse()
    data = response.read()
    conn.close()
    return response.status, data


def _json(response):
    return json.loads(response.decode("utf-8"))


def test_get_token_returns_two_tokens_for_the_demo_login(server):
    status, data = _request(server, "POST", "/api/Auth/GetToken",
                            {"login": "demo", "password": "anything"})
    payload = _json(data)
    assert (status, bool(payload["accessToken"]), bool(payload["refreshToken"])) == (200, True, True)


def test_get_token_rejects_a_login_other_than_demo(server):
    status, data = _request(server, "POST", "/api/Auth/GetToken",
                            {"login": "konkinna", "password": "x"})
    assert (status, _json(data)) == (400, {"Message": "Invalid login or password."})


def test_refresh_token_issues_a_new_pair_for_a_known_refresh_token(server):
    _, data = _request(server, "POST", "/api/Auth/GetToken",
                       {"login": "demo", "password": "x"})
    refresh = _json(data)["refreshToken"]
    status, data = _request(server, "POST", "/api/Auth/RefreshToken",
                            {"refreshToken": refresh})
    assert (status, "accessToken" in _json(data)) == (200, True)


def test_get_profiles_requires_a_bearer_token(server):
    status, _ = _request(server, "GET", "/api/Person/GetProfiles")
    assert status == 401


def test_get_profiles_names_the_demo_person(server):
    token = _login(server)
    status, data = _request(server, "GET", "/api/Person/GetProfiles",
                            authorization="Bearer " + token)
    first = _json(data)[0]
    assert (status, first["personFIO"]) == (200, "Иванов Иван Иванович")


def test_get_info_has_a_main_job_and_an_hourly_appointment(server):
    token = _login(server)
    status, data = _request(server, "GET", "/api/Person/GetInfo/1",
                            authorization="Bearer " + token)
    salaries = _json(data)["actualSalaries"]
    assert (status, [s["salaryType"] for s in salaries]) == (200, [1, 2])


def test_get_calendar_returns_lessons_for_the_requested_week(server):
    token = _login(server)
    path = "/api/Calendar/GetPersonCalendar/1/2026-12-07/2026-12-13/TimeTable,Event,Private"
    status, data = _request(server, "GET", path, authorization="Bearer " + token)
    days = _json(data)
    monday = next(d for d in days if d["date"] == "2026-12-07")
    assert (status, len(monday["events"]), monday["events"][0]["fullDescription"]) == (200, 3, "ИСТ-110")


def test_get_calendar_has_no_lessons_on_sunday(server):
    token = _login(server)
    path = "/api/Calendar/GetPersonCalendar/1/2026-12-07/2026-12-13/TimeTable,Event,Private"
    _, data = _request(server, "GET", path, authorization="Bearer " + token)
    sunday = next(d for d in _json(data) if d["date"] == "2026-12-13")
    assert sunday["events"] == []


def test_get_study_years_returns_two_years(server):
    token = _login(server)
    status, data = _request(server, "GET", "/api/Exams/GetPersonStudyYears//1",
                            authorization="Bearer " + token)
    assert (status, len(_json(data))) == (200, 2)


def test_get_exams_returns_subjects_with_rooms(server):
    token = _login(server)
    status, data = _request(server, "GET", "/api/Exams/GetPersonExams/1/2025",
                            authorization="Bearer " + token)
    first = _json(data)[0]
    assert (status, first["groupName"], first["roomName"]) == (200, "ИСТм-11", "333г")


def test_get_photo_returns_a_valid_png(server):
    token = _login(server)
    status, data = _request(server, "GET", "/api/files/GetPersonPhotoByName/photo.jpg",
                            authorization="Bearer " + token)
    assert (status, data[:8]) == (200, b"\x89PNG\r\n\x1a\n")


def _login(server):
    _, data = _request(server, "POST", "/api/Auth/GetToken",
                       {"login": "demo", "password": "x"})
    return _json(data)["accessToken"]
