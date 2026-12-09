"""A made-up Exchange Web Services mailbox behind /EWS/Exchange.asmx."""

import base64
import re
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone
from email.utils import format_datetime
from uuid import uuid4

from media import pdf_attachment

TYPES = "http://schemas.microsoft.com/exchange/services/2006/types"
MESSAGES = "http://schemas.microsoft.com/exchange/services/2006/messages"

DEMO_NAME = "Иванов Иван Иванович"
DEMO_EMAIL = "demo@volgatech.net"

DISTINGUISHED = {
    "inbox": "F-in",
    "sentitems": "F-sent",
    "deleteditems": "F-del",
    "outbox": "F-outbox",
    "drafts": "F-drafts",
    "junkemail": "F-junk",
}

DIRECTORY = [
    {"name": DEMO_NAME, "email": DEMO_EMAIL},
    {"name": "Петрова Елена Сергеевна", "email": "petrova@volgatech.net"},
    {"name": "Сидоров Алексей Викторович", "email": "sidorov@volgatech.net"},
    {"name": "Орлов Антон Дмитриевич", "email": "orlovad@volgatech.net"},
    {"name": "Кафедра ИТТС", "email": "kafedra@volgatech.net"},
    {"name": "Научная библиотека", "email": "library@volgatech.net"},
    {"name": "Деканат ИСТ", "email": "dekanat@volgatech.net"},
    {"name": "Отдел кадров", "email": "hr@volgatech.net"},
]


def esc(text):
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def envelope(body):
    return (
        '<?xml version="1.0" encoding="utf-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        'xmlns:t="%s" xmlns:m="%s"><s:Body>%s</s:Body></s:Envelope>'
        % (TYPES, MESSAGES, body)
    )


def _local(tag):
    return tag.rsplit("}", 1)[-1]


def _first(elem, name):
    for child in elem.iter():
        if _local(child.tag) == name:
            return child
    return None


def _all(elem, name):
    return [child for child in elem.iter() if _local(child.tag) == name]


def _text(elem):
    return elem.text if elem is not None else None


def _encode_header(text):
    try:
        text.encode("ascii")
        return text
    except UnicodeEncodeError:
        return "=?utf-8?B?%s?=" % base64.b64encode(text.encode("utf-8")).decode()


def _decode_header(text):
    def replace(match):
        charset, encoding, payload = match.groups()
        raw = payload.encode("ascii")
        data = base64.b64decode(raw) if encoding.lower() == "b" else _qdecode(raw)
        return data.decode(charset, errors="replace")

    return re.sub(r"=\?([^?]+)\?([bBqQ])\?([^?]*)\?=", replace, text)


def _qdecode(data):
    import quopri

    return quopri.decodestring(data)


def _wrap(text):
    return "\r\n".join(text[i : i + 76] for i in range(0, len(text), 76))


def build_mime(from_name, from_email, to, subject, body, when, attachments=None):
    """A complete RFC 822 message with CRLF line endings."""
    parts = []
    if attachments:
        boundary = "----=_demo_" + uuid4().hex
        parts.append("--%s" % boundary)
        parts.append("Content-Type: text/plain; charset=utf-8")
        parts.append("Content-Transfer-Encoding: base64")
        parts.append("")
        parts.append(_wrap(base64.b64encode(body.encode("utf-8")).decode()))
        for filename, ctype, data in attachments:
            parts.append("--%s" % boundary)
            parts.append('Content-Type: %s; name="%s"' % (ctype, filename))
            parts.append('Content-Disposition: attachment; filename="%s"' % filename)
            parts.append("Content-Transfer-Encoding: base64")
            parts.append("")
            parts.append(_wrap(base64.b64encode(data).decode()))
        parts.append("--%s--" % boundary)
        headers = ['Content-Type: multipart/mixed; boundary="%s"' % boundary]
    else:
        headers = ["Content-Type: text/plain; charset=utf-8",
                   "Content-Transfer-Encoding: base64"]
        parts.append(_wrap(base64.b64encode(body.encode("utf-8")).decode()))
    lines = [
        "From: %s <%s>" % (_encode_header(from_name), from_email),
        "To: %s" % to,
        "Subject: %s" % _encode_header(subject),
        "Date: %s" % format_datetime(when),
        "Message-ID: <%s@volgatech.net>" % uuid4().hex[:16],
        "MIME-Version: 1.0",
    ] + headers + [""] + parts
    return ("\r\n".join(lines) + "\r\n").encode("utf-8")


def _mime_headers(mime_text):
    head, _, _ = mime_text.partition("\r\n\r\n")
    headers = {}
    for raw in head.split("\r\n"):
        if not raw or raw[0] in " \t":
            continue
        name, sep, value = raw.partition(":")
        if sep:
            headers[name.strip().lower()] = value.strip()
    return headers


def _parse_time(text):
    try:
        return datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError:
        return None


class Folder:
    """A mail folder with a stable id and an Exchange folder class."""

    def __init__(self, folder_id, name, folder_class="IPF.Note"):
        self.id = folder_id
        self.name = name
        self.cls = folder_class


class Message:
    """One message: list fields plus the full MIME for GetItem."""

    def __init__(self, message_id, subject, from_name, from_email, received,
                 mime, display_to="", body="", seen=True, has_attachments=False,
                 last_verb=0, pinned=False, send_at=None):
        self.id = message_id
        self.subject = subject
        self.from_name = from_name
        self.from_email = from_email
        self.received = received
        self.mime = mime
        self.display_to = display_to
        self.body = body
        self.seen = seen
        self.has_attachments = has_attachments
        self.last_verb = last_verb
        self.pinned = pinned
        self.send_at = send_at
        self.size = len(mime)
        self.folder_id = None


class Exchange:
    """The mailbox: seeded folders and messages, mutated by the SOAP calls."""

    def __init__(self):
        self.folders = [
            Folder("F-in", "Входящие"),
            Folder("F-sent", "Отправленные"),
            Folder("F-drafts", "Черновики"),
            Folder("F-del", "Удалённые"),
            Folder("F-outbox", "Исходящие"),
            Folder("F-archive", "Архив"),
            Folder("F-projects", "Проекты"),
            Folder("F-calendar", "Календарь", "IPF.Appointment"),
        ]
        self._by_id = {folder.id: [] for folder in self.folders}
        self._seq = 0
        self.directory = DIRECTORY
        self.oof_state = "Disabled"
        self.oof_message = ""
        self.oof_external = True
        self.oof_start = None
        self.oof_end = None
        self._seed()

    def handle(self, body):
        """Answer one SOAP request, dispatching by its operation."""
        root = ET.fromstring(body)
        text = body.decode("utf-8", errors="replace")
        if _first(root, "GetFolder") is not None:
            return self._get_folder(root)
        if _first(root, "FindFolder") is not None:
            return self._find_folder(root)
        if _first(root, "FindItem") is not None:
            return self._find_item(root, text)
        if _first(root, "GetItem") is not None:
            return self._get_item(root)
        if _first(root, "UpdateItem") is not None:
            return self._update_item(root, text)
        if _first(root, "MoveItem") is not None:
            return self._move_item(root)
        if _first(root, "DeleteItem") is not None:
            return self._delete_item(root)
        if _first(root, "CreateItem") is not None:
            return self._create_item(root)
        if _first(root, "ResolveNames") is not None:
            return self._resolve_names(root)
        if _first(root, "GetUserConfiguration") is not None:
            return self._user_configuration()
        if _first(root, "GetUserOofSettingsRequest") is not None:
            return self._get_oof()
        if _first(root, "SetUserOofSettingsRequest") is not None:
            return self._set_oof(root)
        if _first(root, "CreateFolder") is not None:
            return self._create_folder(root)
        return self._error("unknown operation")

    def _seed(self):
        now = datetime.now(timezone.utc)
        self._add("F-in", "Расписание сессии", "Деканат ИСТ", "dekanat@volgatech.net",
                  now - timedelta(hours=2),
                  "Уважаемые коллеги, расписание зимней сессии во вложении.",
                  seen=False, attachments=[("raspisanie.pdf", "application/pdf",
                                           pdf_attachment("Raspisanie sessii"))],
                  pinned=True)
        self._add("F-in", "Новые поступления литературы", "Научная библиотека",
                  "library@volgatech.net", now - timedelta(days=1),
                  "В читальный зал поступили новые учебники по программированию.")
        self._add("F-in", "Собрание кафедры в четверг", "Кафедра ИТТС",
                  "kafedra@volgatech.net", now - timedelta(days=2),
                  "В четверг в 15:00 состоится собрание кафедры.", seen=False)
        self._add("F-in", "Материалы к лекции", "Петрова Елена Сергеевна",
                  "petrova@volgatech.net", now - timedelta(days=3),
                  "Иван Иванович, отправляю материалы к завтрашней лекции.",
                  last_verb=102)
        self._add("F-in", "Справка о доходах", "Отдел кадров",
                  "hr@volgatech.net", now - timedelta(days=4),
                  "Ваша справка о доходах готова, можно забрать в отделе кадров.")
        self._add("F-in", "Обновление рабочей программы", "Учебный отдел",
                  "study@volgatech.net", now - timedelta(days=5),
                  "Просим обновить рабочую программу до конца месяца.",
                  seen=False)
        self._add("F-sent", "RE: Материалы к лекции", DEMO_NAME, DEMO_EMAIL,
                  now - timedelta(hours=1),
                  "Спасибо, материалы получил.", to="petrova@volgatech.net")
        self._add("F-sent", "Заявление о переносе занятия", DEMO_NAME, DEMO_EMAIL,
                  now - timedelta(days=2),
                  "Прошу перенести занятие на следующую неделю.",
                  to="dekanat@volgatech.net")
        self._add("F-drafts", "Черновик отчёта", DEMO_NAME, DEMO_EMAIL,
                  now - timedelta(hours=6),
                  "Отчёт по итогам семестра.", to="kafedra@volgatech.net")
        self._add("F-del", "Не интересно", "Реклама", "ads@example.net",
                  now - timedelta(days=10),
                  "Рекламное письмо.")
        self._add("F-outbox", "Напоминание о собрании", DEMO_NAME, DEMO_EMAIL,
                  now,
                  "Напоминаю о собрании кафедры.",
                  to="kafedra@volgatech.net",
                  send_at=now + timedelta(days=2))

    def _add(self, folder_id, subject, from_name, from_email, received, body,
             to=DEMO_EMAIL, seen=True, attachments=None, last_verb=0,
             pinned=False, send_at=None):
        mime = build_mime(from_name, from_email, to, subject, body, received,
                          attachments)
        message = Message(self._next_id(), subject, from_name, from_email,
                          received, mime, display_to=to, body=body, seen=seen,
                          has_attachments=bool(attachments), last_verb=last_verb,
                          pinned=pinned, send_at=send_at)
        message.folder_id = folder_id
        self._by_id[folder_id].append(message)

    def _next_id(self):
        self._seq += 1
        return "AA%05d" % self._seq

    def _messages_of(self, folder_id):
        return self._by_id.get(folder_id, [])

    def _find_message(self, item_id):
        for messages in self._by_id.values():
            for message in messages:
                if message.id == item_id:
                    return message
        return None

    def _unread(self, folder_id):
        return sum(1 for message in self._messages_of(folder_id)
                   if not message.seen)

    def _parent_folder(self, root):
        dist = _first(root, "DistinguishedFolderId")
        if dist is not None:
            return DISTINGUISHED.get(dist.get("Id"), dist.get("Id"))
        folder = _first(root, "FolderId")
        return folder.get("Id") if folder is not None else None

    def _success(self, root_name):
        return envelope(
            "<m:%sResponse><m:ResponseMessages>"
            "<m:%sResponseMessage ResponseClass=\"Success\">"
            "<m:ResponseCode>NoError</m:ResponseCode></m:%sResponseMessage>"
            "</m:ResponseMessages></m:%sResponse>"
            % (root_name, root_name, root_name, root_name)
        )

    def _error(self, message):
        return envelope(
            '<m:ResponseMessages><m:ResponseMessage ResponseClass="Error">'
            '<m:MessageText>%s</m:MessageText></m:ResponseMessage>'
            "</m:ResponseMessages>" % esc(message)
        )

    def _get_folder(self, root):
        if any(e.get("PropertyTag", "").lower() == "0x666e"
               for e in _all(root, "ExtendedFieldURI")):
            return self._send_quota()
        if any(e.get("FieldURI") == "folder:UnreadCount"
               for e in _all(root, "FieldURI")):
            return self._inbox_unread()
        return self._system_roles()

    def _system_roles(self):
        roles = [("F-in", True), ("F-sent", True), ("F-drafts", True),
                 ("F-del", True), ("F-junk", False), ("F-outbox", True)]
        messages = ""
        for folder_id, ok in roles:
            if ok:
                messages += (
                    '<m:GetFolderResponseMessage ResponseClass="Success">'
                    '<m:Folders><t:Folder><t:FolderId Id="%s" ChangeKey="AQAA"/>'
                    "</t:Folder></m:Folders></m:GetFolderResponseMessage>" % folder_id
                )
            else:
                messages += (
                    '<m:GetFolderResponseMessage ResponseClass="Error">'
                    '<m:MessageText>not found</m:MessageText>'
                    "</m:GetFolderResponseMessage>"
                )
        return envelope(
            "<m:GetFolderResponse><m:ResponseMessages>%s</m:ResponseMessages>"
            "</m:GetFolderResponse>" % messages
        )

    def _inbox_unread(self):
        return envelope(
            '<m:GetFolderResponse><m:ResponseMessages>'
            '<m:GetFolderResponseMessage ResponseClass="Success"><m:Folders>'
            '<t:Folder><t:FolderId Id="F-in" ChangeKey="AQAA"/>'
            "<t:UnreadCount>%d</t:UnreadCount></t:Folder></m:Folders>"
            "</m:GetFolderResponseMessage></m:ResponseMessages></m:GetFolderResponse>"
            % self._unread("F-in")
        )

    def _send_quota(self):
        return envelope(
            '<m:GetFolderResponse><m:ResponseMessages>'
            '<m:GetFolderResponseMessage ResponseClass="Success"><m:Folders>'
            '<t:Folder><t:FolderId Id="root" ChangeKey="AQAA"/>'
            '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0x666e" '
            'PropertyType="Integer"/><t:Value>2097152</t:Value></t:ExtendedProperty>'
            "</t:Folder></m:Folders></m:GetFolderResponseMessage>"
            '<m:GetFolderResponseMessage ResponseClass="Error">'
            '<m:MessageText>not found</m:MessageText></m:GetFolderResponseMessage>'
            "</m:ResponseMessages></m:GetFolderResponse>"
        )

    def _find_folder(self, root):
        if any(e.get("PropertyTag", "").lower() == "0xe08"
               for e in _all(root, "ExtendedFieldURI")):
            return self._folder_sizes()
        return self._folder_list()

    def _folder_list(self):
        entries = []
        for folder in self.folders:
            entries.append(
                '<t:Folder><t:FolderId Id="%s"/><t:DisplayName>%s</t:DisplayName>'
                '<t:FolderClass>%s</t:FolderClass><t:UnreadCount>%d</t:UnreadCount>'
                "</t:Folder>"
                % (esc(folder.id), esc(folder.name), esc(folder.cls),
                   self._unread(folder.id))
            )
        return envelope(
            '<m:FindFolderResponse><m:ResponseMessages>'
            '<m:FindFolderResponseMessage ResponseClass="Success">'
            '<m:RootFolder TotalItemsInView="%d" IncludesLastItemInRange="true">'
            "<t:Folders>%s</t:Folders></m:RootFolder></m:FindFolderResponseMessage>"
            "</m:ResponseMessages></m:FindFolderResponse>"
            % (len(self.folders), "".join(entries))
        )

    def _folder_sizes(self):
        entries = []
        for folder in self.folders:
            messages = self._messages_of(folder.id)
            size = sum(message.size for message in messages)
            entries.append(
                '<t:Folder><t:FolderId Id="%s"/><t:ParentFolderId Id="root"/>'
                '<t:DisplayName>%s</t:DisplayName><t:TotalCount>%d</t:TotalCount>'
                '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0xe08" '
                'PropertyType="Long"/><t:Value>%d</t:Value></t:ExtendedProperty>'
                "</t:Folder>"
                % (esc(folder.id), esc(folder.name), len(messages), size)
            )
        return envelope(
            '<m:FindFolderResponse><m:ResponseMessages>'
            '<m:FindFolderResponseMessage ResponseClass="Success"><m:RootFolder>'
            "<t:Folders>%s</t:Folders></m:RootFolder></m:FindFolderResponseMessage>"
            "</m:ResponseMessages></m:FindFolderResponse>" % "".join(entries)
        )

    def _find_item(self, root, text):
        if _first(root, "IsGreaterThan") is not None:
            return self._pinned_ids(root)
        return self._item_page(root, text)

    def _pinned_ids(self, root):
        folder_id = self._parent_folder(root)
        items = "".join(
            '<t:Message><t:ItemId Id="%s" ChangeKey="AQAA"/></t:Message>'
            % message.id
            for message in self._messages_of(folder_id)
            if message.pinned
        )
        return envelope(
            '<m:FindItemResponse><m:ResponseMessages>'
            '<m:FindItemResponseMessage ResponseClass="Success">'
            '<m:RootFolder IncludesLastItemInRange="true"><t:Items>%s</t:Items>'
            "</m:RootFolder></m:FindItemResponseMessage></m:ResponseMessages>"
            "</m:FindItemResponse>" % items
        )

    def _item_page(self, root, text):
        folder_id = self._parent_folder(root)
        messages = list(self._messages_of(folder_id))
        query = _first(root, "QueryString")
        if query is not None:
            needle = (query.text or "").strip().lower()
            messages = [m for m in messages
                        if needle in (m.subject + " " + m.from_name + " " +
                                      m.from_email + " " + m.body).lower()]
        contains = _first(root, "Contains")
        if query is None and contains is not None:
            constant = _first(contains, "Constant")
            needle = (constant.get("Value") if constant is not None else "") or ""
            messages = [m for m in messages
                        if needle.lower() in m.subject.lower()]
        wants_renew = "ReceivedOrRenewTime" in text
        if wants_renew:
            messages.sort(key=lambda m: m.received
                          if not m.pinned else datetime.max.replace(tzinfo=timezone.utc),
                          reverse=True)
        else:
            messages.sort(key=lambda m: m.received, reverse=True)
        view = _first(root, "IndexedPageItemView")
        offset = int(view.get("Offset", "0")) if view is not None else 0
        count = int(view.get("MaxEntriesReturned", "20")) if view is not None else 20
        page = messages[offset : offset + count]
        items = "".join(self._item_xml(m, wants_renew) for m in page)
        has_more = offset + count < len(messages)
        return envelope(
            '<m:FindItemResponse><m:ResponseMessages>'
            '<m:FindItemResponseMessage ResponseClass="Success">'
            '<m:RootFolder IndexedPagingOffset="%d" TotalItemsInView="%d" '
            'IncludesLastItemInRange="%s"><t:Items>%s</t:Items></m:RootFolder>'
            "</m:FindItemResponseMessage></m:ResponseMessages></m:FindItemResponse>"
            % (offset + len(page), len(messages),
               "false" if has_more else "true", items)
        )

    def _item_xml(self, message, wants_renew):
        parts = ['<t:ItemId Id="%s" ChangeKey="AQAA"/>' % message.id]
        parts.append("<t:Subject>%s</t:Subject>" % esc(message.subject))
        parts.append("<t:DateTimeReceived>%s</t:DateTimeReceived>"
                     % message.received.strftime("%Y-%m-%dT%H:%M:%SZ"))
        parts.append("<t:HasAttachments>%s</t:HasAttachments>"
                     % ("true" if message.has_attachments else "false"))
        parts.append("<t:Size>%d</t:Size>" % message.size)
        parts.append("<t:DisplayTo>%s</t:DisplayTo>" % esc(message.display_to))
        if message.last_verb:
            parts.append(
                '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0x1081" '
                'PropertyType="Integer"/><t:Value>%d</t:Value></t:ExtendedProperty>'
                % message.last_verb
            )
        parts.append(
            '<t:From><t:Mailbox><t:Name>%s</t:Name>'
            '<t:EmailAddress>%s</t:EmailAddress><t:RoutingType>SMTP</t:RoutingType>'
            "</t:Mailbox></t:From>" % (esc(message.from_name),
                                       esc(message.from_email))
        )
        parts.append("<t:IsRead>%s</t:IsRead>"
                     % ("true" if message.seen else "false"))
        if wants_renew:
            renew = ("4500-09-01T00:00:00Z" if message.pinned
                     else message.received.strftime("%Y-%m-%dT%H:%M:%SZ"))
            parts.append("<t:ReceivedOrRenewTime>%s</t:ReceivedOrRenewTime>" % renew)
        if message.send_at is not None:
            parts.append(
                '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0x3FEF" '
                'PropertyType="SystemTime"/><t:Value>%s</t:Value></t:ExtendedProperty>'
                % message.send_at.strftime("%Y-%m-%dT%H:%M:%S.000Z")
            )
        return "<t:Message>%s</t:Message>" % "".join(parts)

    def _get_item(self, root):
        item_id = _first(root, "ItemId").get("Id")
        message = self._find_message(item_id)
        if message is None:
            return envelope(
                '<m:GetItemResponse><m:ResponseMessages>'
                '<m:GetItemResponseMessage ResponseClass="Error">'
                '<m:MessageText>The specified object was not found in the store.'
                "</m:MessageText><m:ResponseCode>ErrorItemNotFound</m:ResponseCode>"
                "</m:GetItemResponseMessage></m:ResponseMessages></m:GetItemResponse>"
            )
        mime = base64.b64encode(message.mime).decode()
        return envelope(
            '<m:GetItemResponse><m:ResponseMessages>'
            '<m:GetItemResponseMessage ResponseClass="Success"><m:Items><t:Message>'
            '<t:MimeContent CharacterSet="UTF-8">%s</t:MimeContent>'
            "</t:Message></m:Items></m:GetItemResponseMessage></m:ResponseMessages>"
            "</m:GetItemResponse>" % mime
        )

    def _update_item(self, root, text):
        item_id = _first(root, "ItemId").get("Id")
        message = self._find_message(item_id)
        if message is None:
            return self._success("UpdateItem")
        if "message:IsRead" in text:
            is_read = _first(root, "IsRead")
            message.seen = (_text(is_read) or "").strip().lower() != "false"
        elif "0x0F02" in text:
            message.pinned = _first(root, "DeleteItemField") is None
        return self._success("UpdateItem")

    def _move_item(self, root):
        target = self._parent_folder(root)
        for item in _all(root, "ItemId"):
            self._move_message(item.get("Id"), target)
        return self._success("MoveItem")

    def _move_message(self, item_id, target):
        message = self._find_message(item_id)
        if message is None or target is None:
            return
        self._by_id[message.folder_id].remove(message)
        message.folder_id = target
        self._by_id.setdefault(target, []).insert(0, message)

    def _delete_item(self, root):
        delete = _first(root, "DeleteItem")
        permanently = (delete.get("DeleteType") if delete is not None else "") == "SoftDelete"
        for item in _all(root, "ItemId"):
            self._delete_message(item.get("Id"), permanently)
        return self._success("DeleteItem")

    def _delete_message(self, item_id, permanently):
        message = self._find_message(item_id)
        if message is None:
            return
        self._by_id[message.folder_id].remove(message)
        if permanently:
            return
        message.folder_id = "F-del"
        self._by_id["F-del"].insert(0, message)

    def _create_item(self, root):
        mime_content = _first(root, "MimeContent")
        mime = (base64.b64decode((mime_content.text or "").strip())
                if mime_content is not None else b"")
        send_at = None
        for prop in _all(root, "ExtendedProperty"):
            uri = _first(prop, "ExtendedFieldURI")
            if uri is not None and uri.get("PropertyTag", "").lower() == "0x3fef":
                value = _first(prop, "Value")
                if value is not None and value.text:
                    send_at = _parse_time(value.text)
        headers = _mime_headers(mime.decode("utf-8", errors="replace"))
        subject = _decode_header(headers.get("subject", "Без темы"))
        display_to = _decode_header(headers.get("to", ""))
        message = Message(self._next_id(), subject, DEMO_NAME, DEMO_EMAIL,
                          datetime.now(timezone.utc), mime, display_to=display_to,
                          body="", seen=True, send_at=send_at)
        message.folder_id = "F-outbox" if send_at is not None else "F-sent"
        self._by_id[message.folder_id].insert(0, message)
        return self._success("CreateItem")

    def _resolve_names(self, root):
        entry = _first(root, "UnresolvedEntry")
        query = (_text(entry) or "").strip().lower()
        results = [d for d in self.directory
                   if query in d["name"].lower() or query in d["email"].lower()]
        if not results:
            return envelope(
                '<m:ResolveNamesResponse><m:ResponseMessages>'
                '<m:ResolveNamesResponseMessage ResponseClass="Error">'
                '<m:MessageText>No results were found.</m:MessageText>'
                '<m:ResponseCode>ErrorNameResolutionNoResults</m:ResponseCode>'
                "</m:ResolveNamesResponseMessage></m:ResponseMessages>"
                "</m:ResolveNamesResponse>"
            )
        resolutions = "".join(
            '<t:Resolution><t:Mailbox><t:Name>%s</t:Name>'
            '<t:EmailAddress>%s</t:EmailAddress><t:RoutingType>SMTP</t:RoutingType>'
            '<t:MailboxType>Mailbox</t:MailboxType></t:Mailbox></t:Resolution>'
            % (esc(d["name"]), esc(d["email"])) for d in results
        )
        return envelope(
            '<m:ResolveNamesResponse><m:ResponseMessages>'
            '<m:ResolveNamesResponseMessage ResponseClass="Warning">'
            '<m:ResolutionSet TotalItemsInView="%d" IncludesLastItemInRange="true">'
            "%s</m:ResolutionSet></m:ResolveNamesResponseMessage>"
            "</m:ResponseMessages></m:ResolveNamesResponse>"
            % (len(results), resolutions)
        )

    def _user_configuration(self):
        entries = [
            ("signaturetext", "С уважением,\nИванов Иван Иванович"),
            ("ArchiveFolderId", "F-archive"),
        ]
        dictionary = "".join(
            "<t:DictionaryEntry><t:DictionaryKey><t:Type>String</t:Type>"
            "<t:Value>%s</t:Value></t:DictionaryKey>"
            "<t:DictionaryValue><t:Type>String</t:Type><t:Value>%s</t:Value>"
            "</t:DictionaryValue></t:DictionaryEntry>" % (esc(key), esc(value))
            for key, value in entries
        )
        return envelope(
            '<m:GetUserConfigurationResponse><m:ResponseMessages>'
            '<m:GetUserConfigurationResponseMessage ResponseClass="Success">'
            "<m:UserConfiguration><t:Dictionary>%s</t:Dictionary>"
            "</m:UserConfiguration></m:GetUserConfigurationResponseMessage>"
            "</m:ResponseMessages></m:GetUserConfigurationResponse>" % dictionary
        )

    def _get_oof(self):
        duration = ""
        if self.oof_state == "Scheduled" and self.oof_start and self.oof_end:
            duration = ("<t:Duration><t:StartTime>%s</t:StartTime>"
                        "<t:EndTime>%s</t:EndTime></t:Duration>"
                        % (self.oof_start, self.oof_end))
        external = "All" if self.oof_external else "None"
        html = "<html><body>%s</body></html>" % self.oof_message.replace("\n", "<br>")
        return envelope(
            "<m:GetUserOofSettingsResponse>"
            '<m:ResponseMessage ResponseClass="Success">'
            "<m:ResponseCode>NoError</m:ResponseCode></m:ResponseMessage>"
            "<t:OofSettings><t:OofState>%s</t:OofState>"
            "<t:ExternalAudience>%s</t:ExternalAudience>%s"
            "<t:InternalReply><t:Message>%s</t:Message></t:InternalReply>"
            "<t:ExternalReply><t:Message>%s</t:Message></t:ExternalReply>"
            "</t:OofSettings><t:AllowExternalOof>All</t:AllowExternalOof>"
            "</m:GetUserOofSettingsResponse>"
            % (self.oof_state, external, duration, esc(html), esc(html))
        )

    def _set_oof(self, root):
        oof = _first(root, "UserOofSettings")
        if oof is not None:
            state = _first(oof, "OofState")
            self.oof_state = _text(state) if state is not None else "Disabled"
            audience = _first(oof, "ExternalAudience")
            self.oof_external = (_text(audience) == "All"
                                 if audience is not None else True)
            duration = _first(oof, "Duration")
            if duration is not None:
                start = _first(duration, "StartTime")
                end = _first(duration, "EndTime")
                self.oof_start = _text(start) if start is not None else None
                self.oof_end = _text(end) if end is not None else None
            internal = _first(oof, "InternalReply")
            message = _first(internal, "Message") if internal is not None else None
            self.oof_message = _text(message) or ""
        return envelope(
            "<m:SetUserOofSettingsResponse>"
            '<m:ResponseMessage ResponseClass="Success">'
            "<m:ResponseCode>NoError</m:ResponseCode></m:ResponseMessage>"
            "</m:SetUserOofSettingsResponse>"
        )

    def _create_folder(self, root):
        name = _first(root, "DisplayName")
        display = _text(name) if name is not None else "Новая папка"
        folder_id = "F-" + uuid4().hex[:8]
        self.folders.append(Folder(folder_id, display))
        self._by_id[folder_id] = []
        return envelope(
            '<m:CreateFolderResponse><m:ResponseMessages>'
            '<m:CreateFolderResponseMessage ResponseClass="Success"><m:Folders>'
            '<t:Folder><t:FolderId Id="%s" ChangeKey="AQAA"/></t:Folder>'
            "</m:Folders></m:CreateFolderResponseMessage></m:ResponseMessages>"
            "</m:CreateFolderResponse>" % esc(folder_id)
        )
