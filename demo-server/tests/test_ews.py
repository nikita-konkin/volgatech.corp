"""Tests that replay the app's SOAP requests against the mailbox."""

import base64
import xml.etree.ElementTree as ET

from support import connect, envelope, negotiate, post, sign_in, type3


def _local(tag):
    return tag.rsplit("}", 1)[-1]


def _find_all(text, name):
    root = ET.fromstring(text)
    return [e for e in root.iter() if _local(e.tag) == name]


def _texts(text, name):
    return [e.text for e in _find_all(text, name)]


def _ids(text):
    return [e.get("Id") for e in _find_all(text, "ItemId")]


def _folder_ids(text):
    return [e.get("Id") for e in _find_all(text, "FolderId")]


GET_SYSTEM_FOLDERS = (
    "<m:GetFolder><m:FolderShape><t:BaseShape>IdOnly</t:BaseShape></m:FolderShape>"
    "<m:FolderIds>"
    '<t:DistinguishedFolderId Id="inbox"/>'
    '<t:DistinguishedFolderId Id="sentitems"/>'
    '<t:DistinguishedFolderId Id="drafts"/>'
    '<t:DistinguishedFolderId Id="deleteditems"/>'
    '<t:DistinguishedFolderId Id="junkemail"/>'
    '<t:DistinguishedFolderId Id="outbox"/>'
    "</m:FolderIds></m:GetFolder>"
)

FIND_FOLDERS = (
    '<m:FindFolder Traversal="Deep"><m:FolderShape><t:BaseShape>IdOnly</t:BaseShape>'
    "<t:AdditionalProperties>"
    '<t:FieldURI FieldURI="folder:DisplayName"/>'
    '<t:FieldURI FieldURI="folder:FolderClass"/>'
    '<t:FieldURI FieldURI="folder:UnreadCount"/>'
    "</t:AdditionalProperties></m:FolderShape>"
    '<m:ParentFolderIds><t:DistinguishedFolderId Id="msgfolderroot"/></m:ParentFolderIds>'
    "</m:FindFolder>"
)


def _find_items(parent):
    return (
        '<m:FindItem Traversal="Shallow"><m:ItemShape><t:BaseShape>IdOnly</t:BaseShape>'
        "<t:AdditionalProperties>"
        '<t:FieldURI FieldURI="item:Subject"/>'
        '<t:FieldURI FieldURI="item:DateTimeReceived"/>'
        '<t:FieldURI FieldURI="item:HasAttachments"/>'
        '<t:FieldURI FieldURI="item:Size"/>'
        '<t:FieldURI FieldURI="item:DisplayTo"/>'
        '<t:FieldURI FieldURI="message:From"/>'
        '<t:FieldURI FieldURI="message:IsRead"/>'
        '<t:ExtendedFieldURI PropertyTag="0x1081" PropertyType="Integer"/>'
        "</t:AdditionalProperties></m:ItemShape>"
        '<m:IndexedPageItemView MaxEntriesReturned="40" Offset="0" BasePoint="Beginning"/>'
        '<m:SortOrder><t:FieldOrder Order="Descending">'
        '<t:FieldURI FieldURI="item:DateTimeReceived"/></t:FieldOrder></m:SortOrder>'
        "<m:ParentFolderIds>%s</m:ParentFolderIds></m:FindItem>" % parent
    )


FIND_ITEMS_INBOX = _find_items('<t:DistinguishedFolderId Id="inbox"/>')
FIND_ITEMS_SENT = _find_items('<t:FolderId Id="F-sent"/>')
FIND_ITEMS_OUTBOX = _find_items('<t:FolderId Id="F-outbox"/>')
FIND_ITEMS_PROJECTS = _find_items('<t:FolderId Id="F-projects"/>')
FIND_ITEMS_DELETED = _find_items('<t:FolderId Id="F-del"/>')


def _get_mime(item_id):
    return (
        "<m:GetItem><m:ItemShape><t:BaseShape>IdOnly</t:BaseShape>"
        "<t:IncludeMimeContent>true</t:IncludeMimeContent></m:ItemShape>"
        '<m:ItemIds><t:ItemId Id="%s"/></m:ItemIds></m:GetItem>' % item_id
    )


def _set_read(item_id, seen):
    return (
        '<m:UpdateItem MessageDisposition="SaveOnly" ConflictResolution="AlwaysOverwrite" '
        'SuppressReadReceipts="true"><m:ItemChanges><t:ItemChange>'
        '<t:ItemId Id="%s"/><t:Updates><t:SetItemField>'
        '<t:FieldURI FieldURI="message:IsRead"/><t:Message><t:IsRead>%s</t:IsRead>'
        "</t:Message></t:SetItemField></t:Updates></t:ItemChange></m:ItemChanges>"
        "</m:UpdateItem>" % (item_id, "true" if seen else "false")
    )


def _create_item(mime, send_at=None):
    deferred = ""
    if send_at is not None:
        deferred = (
            '<t:ExtendedProperty><t:ExtendedFieldURI PropertyTag="0x3FEF" '
            'PropertyType="SystemTime"/><t:Value>%s</t:Value></t:ExtendedProperty>'
            % send_at
        )
    encoded = base64.b64encode(mime).decode()
    return (
        '<m:CreateItem MessageDisposition="SendAndSaveCopy"><m:SavedItemFolderId>'
        '<t:DistinguishedFolderId Id="sentitems"/></m:SavedItemFolderId><m:Items>'
        '<t:Message><t:MimeContent CharacterSet="UTF-8">%s</t:MimeContent>%s'
        "</t:Message></m:Items></m:CreateItem>" % (encoded, deferred)
    )


def _signed_in(server, first=envelope(GET_SYSTEM_FOLDERS)):
    conn = connect("127.0.0.1", server.server_address[1])
    status, body = sign_in(conn, first)
    assert status == 200
    return conn


def _first_id(server):
    conn = _signed_in(server)
    _, body = post(conn, envelope(FIND_ITEMS_INBOX))
    conn.close()
    return _ids(body)[0]


def test_the_system_folder_get_folder_names_every_role(server):
    conn = _signed_in(server)
    _, body = post(conn, envelope(GET_SYSTEM_FOLDERS))
    conn.close()
    assert _folder_ids(body) == ["F-in", "F-sent", "F-drafts", "F-del", "F-outbox"]


def test_find_folder_lists_the_seeded_mail_folders(server):
    conn = _signed_in(server)
    _, body = post(conn, envelope(FIND_FOLDERS))
    conn.close()
    names = _texts(body, "DisplayName")
    assert ("Входящие" in names and "Архив" in names and "Проекты" in names)


def test_find_item_returns_the_newest_inbox_message_first(server):
    conn = _signed_in(server)
    _, body = post(conn, envelope(FIND_ITEMS_INBOX))
    conn.close()
    assert _texts(body, "Subject")[0] == "Расписание сессии"


def test_find_item_flags_the_unread_message_and_its_attachment(server):
    conn = _signed_in(server)
    _, body = post(conn, envelope(FIND_ITEMS_INBOX))
    conn.close()
    assert (_texts(body, "IsRead")[0], _texts(body, "HasAttachments")[0]) == (
        "false",
        "true",
    )


def test_get_item_returns_mime_with_the_pdf_attachment(server):
    item_id = _first_id(server)
    conn = _signed_in(server)
    _, body = post(conn, envelope(_get_mime(item_id)))
    conn.close()
    mime = base64.b64decode(_texts(body, "MimeContent")[0]).decode()
    assert ("raspisanie.pdf" in mime and "application/pdf" in mime)


def test_update_item_marks_a_message_as_read(server):
    item_id = _first_id(server)
    conn = _signed_in(server)
    post(conn, envelope(_set_read(item_id, True)))
    _, body = post(conn, envelope(FIND_ITEMS_INBOX))
    conn.close()
    read = _texts(body, "IsRead")[_ids(body).index(item_id)]
    assert read == "true"


def test_create_item_files_a_sent_message_under_sent_items(server):
    conn = _signed_in(server)
    mime = "Subject: Тестовое\r\nTo: petrova@volgatech.net\r\n\r\nhello".encode("utf-8")
    post(conn, envelope(_create_item(mime)))
    _, body = post(conn, envelope(FIND_ITEMS_SENT))
    conn.close()
    assert _texts(body, "Subject")[0] == "Тестовое"


def test_create_item_with_a_deferred_time_lands_in_the_outbox(server):
    conn = _signed_in(server)
    mime = b"Subject: later\r\nTo: kafedra@volgatech.net\r\n\r\nlater"
    post(conn, envelope(_create_item(mime, send_at="2026-12-20T08:00:00.000Z")))
    _, body = post(conn, envelope(FIND_ITEMS_OUTBOX))
    conn.close()
    assert _texts(body, "Subject")[0] == "later"


def test_resolve_names_finds_the_demo_mailbox(server):
    conn = _signed_in(server)
    _, body = post(conn, envelope(
        '<m:ResolveNames ReturnFullContactData="false" SearchScope="ActiveDirectory">'
        "<m:UnresolvedEntry>demo</m:UnresolvedEntry></m:ResolveNames>"
    ))
    conn.close()
    assert "demo@volgatech.net" in _texts(body, "EmailAddress")


def test_get_user_configuration_returns_the_signature_and_archive(server):
    conn = _signed_in(server)
    _, body = post(conn, envelope(
        '<m:GetUserConfiguration><m:UserConfigurationName Name="OWA.UserOptions">'
        '<t:DistinguishedFolderId Id="root"/></m:UserConfigurationName>'
        "<m:UserConfigurationProperties>Dictionary</m:UserConfigurationProperties>"
        "</m:GetUserConfiguration>"
    ))
    conn.close()
    values = _texts(body, "Value")
    assert "F-archive" in values and any("Иванов Иван Иванович" in v for v in values)


def test_the_out_of_office_reply_is_off_by_default_and_can_be_enabled(server):
    conn = _signed_in(server)
    _, first = post(conn, envelope(
        '<m:GetUserOofSettingsRequest><t:Mailbox><t:Address>demo@volgatech.net'
        "</t:Address></t:Mailbox></m:GetUserOofSettingsRequest>"
    ))
    post(conn, envelope(
        "<m:SetUserOofSettingsRequest><t:Mailbox><t:Address>demo@volgatech.net"
        "</t:Address></t:Mailbox><t:UserOofSettings><t:OofState>Enabled</t:OofState>"
        "<t:ExternalAudience>All</t:ExternalAudience>"
        "<t:InternalReply><t:Message>&lt;html&gt;&lt;body&gt;В отпуске&lt;/body&gt;&lt;/html&gt;</t:Message></t:InternalReply>"
        "<t:ExternalReply><t:Message></t:Message></t:ExternalReply>"
        "</t:UserOofSettings></m:SetUserOofSettingsRequest>"
    ))
    _, second = post(conn, envelope(
        '<m:GetUserOofSettingsRequest><t:Mailbox><t:Address>demo@volgatech.net'
        "</t:Address></t:Mailbox></m:GetUserOofSettingsRequest>"
    ))
    conn.close()
    assert (_texts(first, "OofState")[0], _texts(second, "OofState")[0]) == (
        "Disabled",
        "Enabled",
    )


def test_move_item_moves_a_message_to_the_chosen_folder(server):
    item_id = _first_id(server)
    conn = _signed_in(server)
    post(conn, envelope(
        '<m:MoveItem><m:ToFolderId><t:FolderId Id="F-projects"/></m:ToFolderId>'
        '<m:ItemIds><t:ItemId Id="%s"/></m:ItemIds></m:MoveItem>' % item_id
    ))
    _, body = post(conn, envelope(FIND_ITEMS_PROJECTS))
    conn.close()
    assert item_id in _ids(body)


def test_delete_item_moves_a_message_to_deleted_items(server):
    item_id = _first_id(server)
    conn = _signed_in(server)
    post(conn, envelope(
        '<m:DeleteItem DeleteType="MoveToDeletedItems"><m:ItemIds>'
        '<t:ItemId Id="%s"/></m:ItemIds></m:DeleteItem>' % item_id
    ))
    _, inbox = post(conn, envelope(FIND_ITEMS_INBOX))
    _, deleted = post(conn, envelope(FIND_ITEMS_DELETED))
    conn.close()
    assert (item_id not in _ids(inbox), item_id in _ids(deleted)) == (True, True)


def test_a_sign_in_with_another_account_is_refused(server):
    conn = connect("127.0.0.1", server.server_address[1])
    conn.request(
        "POST",
        "/EWS/Exchange.asmx",
        b"",
        {
            "Authorization": "NTLM " + negotiate(),
            "Content-Type": "text/xml; charset=utf-8",
            "Content-Length": "0",
        },
    )
    conn.getresponse().read()
    status, _ = post(conn, envelope(GET_SYSTEM_FOLDERS),
                     "NTLM " + type3("MARSTU", "someone"))
    conn.close()
    assert status == 401
