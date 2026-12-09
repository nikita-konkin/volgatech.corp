"""The cabinet REST API: auth, profile, calendar, exams and the photo."""

import json
import secrets
from datetime import date, timedelta
from urllib.parse import urlparse

from media import png_avatar

PHOTO_NAME = "9f7c2e41-8b3d-4a5e-9c1f-2d4b6a8e0f3a.jpg"

PERSON = {
    "personId": 1,
    "personFIO": "Иванов Иван Иванович",
    "fileName": PHOTO_NAME,
    "birthday": "1985-04-12T00:00:00+03:00",
    "isMale": True,
    "postName": "Старший преподаватель",
    "actualSalaries": [
        {
            "isMainJob": True,
            "salary": 100.0,
            "salaryType": 1,
            "dateBegin": "2015-09-01T00:00:00+03:00",
            "department": {
                "fullName": "Кафедра информационных и телекоммуникационных "
                "технологий и систем связи"
            },
            "dictPost": {"postName": "Старший преподаватель", "postOrder": 1},
        },
        {
            "isMainJob": False,
            "salary": 120.0,
            "salaryType": 2,
            "dateBegin": "2022-09-01T00:00:00+03:00",
            "department": {
                "fullName": "Институт дополнительного профессионального образования"
            },
            "dictPost": {"postName": "Почасовик", "postOrder": 0},
        },
    ],
    "personExperiences": [
        {
            "year": 12,
            "month": 4,
            "dictExperienceType": {"experienceTypeName": "Общий стаж"},
        }
    ],
}

LESSONS = {
    0: [
        ("08:00", "09:30", "Системы искусственного интеллекта", "ИСТ-110",
         "Лекции", "101", "I"),
        ("09:45", "11:15", "Проектирование систем искусственного интеллекта",
         "ИСТ-43", "Лабораторные", "333г", "III"),
        ("11:30", "13:00", "Введение в инженерную деятельность", "ИСТ-110",
         "Практические", "204", "II"),
    ],
    1: [
        ("08:00", "09:30", "Теория информации", "ИСТ-21", "Лекции", "101", "I"),
        ("09:45", "11:15", "Цифровая обработка сигналов", "ИВТ-31",
         "Практические", "438а", "IV"),
        ("11:30", "13:00", "Сети и системы связи", "ИСТ-110", "Лабораторные",
         "205", "II"),
    ],
    2: [
        ("08:00", "09:30", "Микропроцессорные системы", "ИБ-12", "Лекции",
         "301", "III"),
        ("09:45", "11:15", "Системы искусственного интеллекта", "ИСТм-11",
         "Лабораторные", "333г", "III"),
    ],
    3: [
        ("08:00", "09:30", "Антенно-фидерные устройства", "ИСТ-43", "Лекции",
         "101", "I"),
        ("09:45", "11:15", "Теория информации", "ИСТ-21", "Практические",
         "204", "II"),
        ("11:30", "13:00", "Цифровая обработка сигналов", "ИВТ-31",
         "Лабораторные", "438а", "IV"),
    ],
    4: [
        ("08:00", "09:30", "Сети и системы связи", "ИСТ-110", "Практические",
         "205", "II"),
        ("09:45", "11:15", "Микропроцессорные системы", "ИБ-12", "Лабораторные",
         "301", "III"),
    ],
    5: [
        ("09:00", "10:30", "Проектирование систем искусственного интеллекта",
         "ИСТм-11", "Практические", "333г", "III"),
    ],
}


class Cabinet:
    """In-memory stand-in for api.volgatech.net, seeded with one person."""

    def __init__(self):
        self.access = set()
        self.refresh = set()

    def handle(self, method, path, body, headers):
        """Route a request to its endpoint and return (status, bytes, type)."""
        route = urlparse(path).path
        if route == "/api/Auth/GetToken" and method == "POST":
            return self.get_token(body)
        if route == "/api/Auth/RefreshToken" and method == "POST":
            return self.refresh_token(body)
        if self._bearer(headers) not in self.access:
            return self._json(401, {"Error": "invalid_token"})
        if route == "/api/Person/GetProfiles":
            return self._json(200, [self._brief()])
        if route.startswith("/api/Person/GetInfo/"):
            return self._json(200, PERSON)
        if route.startswith("/api/Calendar/GetPersonCalendar/"):
            return self._json(200, self._calendar(route))
        if route.startswith("/api/Exams/GetPersonStudyYears"):
            return self._json(200, self._study_years())
        if route.startswith("/api/Exams/GetPersonExams/"):
            return self._json(200, self._exams(route))
        if route.startswith("/api/files/GetPersonPhotoByName/"):
            return 200, png_avatar(), "image/png"
        return self._json(404, {"Message": "Not found"})

    def get_token(self, body):
        """POST /api/Auth/GetToken: tokens for demo, the real error otherwise."""
        data = _json_body(body)
        login = str(data.get("login", "")).strip().lower().split("@")[0]
        if login != "demo":
            return self._json(400, {"Message": "Invalid login or password."})
        return self._issue()

    def refresh_token(self, body):
        """POST /api/Auth/RefreshToken: a fresh pair for a known refresh token."""
        data = _json_body(body)
        token = data.get("refreshToken")
        if not isinstance(token, str) or token not in self.refresh:
            return self._json(400, {"error": "invalid_grant"})
        return self._issue()

    def _issue(self):
        access = secrets.token_hex(32)
        refresh = secrets.token_hex(32)
        self.access.add(access)
        self.refresh.add(refresh)
        return self._json(200, {"accessToken": access, "refreshToken": refresh})

    def _brief(self):
        return {
            "personId": PERSON["personId"],
            "personFIO": PERSON["personFIO"],
            "fileName": PERSON["fileName"],
        }

    def _study_years(self):
        return [
            {"studyYearValue": 2025, "studyYearName": "2025 / 2026"},
            {"studyYearValue": 2024, "studyYearName": "2024 / 2025"},
        ]

    def _exams(self, route):
        year = route.rstrip("/").split("/")[-1]
        return [
            {
                "buildingName": "III",
                "examDate": "%s-01-15T09:00:00" % year,
                "roomName": "333г",
                "subjectName": "Проектирование систем искусственного интеллекта "
                "в спутниковой и наземной связи",
                "groupName": "ИСТм-11",
            },
            {
                "buildingName": "I",
                "examDate": "%s-01-22T09:00:00" % year,
                "roomName": "101",
                "subjectName": "Системы искусственного интеллекта",
                "groupName": "ИСТ-110",
            },
        ]

    def _calendar(self, route):
        parts = route.strip("/").split("/")
        start = date.fromisoformat(parts[4])
        end = date.fromisoformat(parts[5])
        return [self._day(current) for current in _each_day(start, end)]

    def _day(self, current):
        events = []
        for (begin, end, subject, group, kind, room, building) in LESSONS.get(
            current.weekday(), []
        ):
            week_number = current.isocalendar()[1] % 2 + 1
            events.append(
                {
                    "building": building,
                    "category": "TimeTable",
                    "date": "%sT%s:00" % (current.isoformat(), begin),
                    "description": subject,
                    "fio": "Иванов И.И.",
                    "fullDescription": group,
                    "room": room,
                    "timeBegin": "%s:00" % begin,
                    "timeEnd": "%s:00" % end,
                    "typeWorkName": kind,
                    "weekNumber": week_number,
                    "weekTypeName": "Красная неделя"
                    if week_number == 1
                    else "Синяя неделя",
                }
            )
        return {"date": current.isoformat(), "events": events}

    def _bearer(self, headers):
        authorization = headers.get("Authorization", "")
        if authorization.startswith("Bearer "):
            return authorization[7:]
        return ""

    def _json(self, status, payload):
        return (
            status,
            json.dumps(payload, ensure_ascii=False).encode("utf-8"),
            "application/json; charset=utf-8",
        )


def _json_body(body):
    try:
        return json.loads(body.decode("utf-8"))
    except Exception:
        return {}


def _each_day(start, end):
    current = start
    while current <= end:
        yield current
        current += timedelta(days=1)
