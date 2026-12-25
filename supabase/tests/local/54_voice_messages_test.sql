-- Voice messages follow the rules of every other message, and only a
-- recording has a length.

DO $$
DECLARE
    v_pair UUID;
    v_other UUID;
    v_path TEXT;
    v_insert TEXT := 'INSERT INTO public.messages (couple_id, sender_id, media_type, media_url, media_duration_ms)
                      VALUES (%L, %L, %L, %L, %L)';
BEGIN
    PERFORM tests.add_user('ovoz_a');
    PERFORM tests.add_user('ovoz_b');
    PERFORM tests.add_user('ovoz_c');
    PERFORM tests.add_user('ovoz_d');
    v_pair := tests.make_pair('ovoz_a', 'ovoz_b');
    v_other := tests.make_pair('ovoz_c', 'ovoz_d');
    v_path := v_pair || '/' || tests.uid('ovoz_a') || '_1.m4a';

    PERFORM tests.as_user('ovoz_a');
    PERFORM tests.ok('voice_messages' = ANY (public.get_server_features()), 'the server says that it has them');
    INSERT INTO storage.objects (bucket_id, name) VALUES ('chat-attachments', v_path);
    PERFORM tests.changes(format(v_insert, v_pair, tests.uid('ovoz_a'), 'audio', v_path, 4200), 1,
        'a recording can be sent');
    PERFORM tests.fails_with(format(v_insert, v_pair, tests.uid('ovoz_a'), 'audio', v_path, NULL),
        'messages_media_duration_check', 'a recording needs its length');
    PERFORM tests.fails_with(format(v_insert, v_pair, tests.uid('ovoz_a'), 'audio', v_path, 0),
        'messages_media_duration_check', 'an empty recording is refused');
    PERFORM tests.fails_with(format(v_insert, v_pair, tests.uid('ovoz_a'), 'audio', v_path, 600000),
        'messages_media_duration_check', 'a very long recording is refused');
    PERFORM tests.fails_with(format(v_insert, v_pair, tests.uid('ovoz_a'), 'image', v_path, 4200),
        'messages_media_duration_check', 'a picture has no length');
    PERFORM tests.changes(format(v_insert, v_pair, tests.uid('ovoz_a'), 'image',
        v_pair || '/' || tests.uid('ovoz_a') || '_2.jpg', NULL), 1, 'pictures are sent as before');
    PERFORM tests.refused(format(v_insert, v_pair, tests.uid('ovoz_a'), 'audio',
        v_other || '/' || tests.uid('ovoz_c') || '_1.m4a', 4200), 'a recording of another pair cannot be passed on');
    PERFORM tests.refused(format(v_insert, v_other, tests.uid('ovoz_a'), 'audio', v_path, 4200),
        'a recording cannot be sent into another pair');
    PERFORM tests.refused(format(v_insert, v_pair, tests.uid('ovoz_a'), 'audio', NULL, 4200),
        'a recording needs its file');

    PERFORM tests.as_user('ovoz_b');
    PERFORM tests.ok((SELECT media_duration_ms FROM public.messages WHERE media_type = 'audio') = 4200,
        'the partner sees the recording and its length');
    PERFORM tests.ok((SELECT COUNT(*) FROM storage.objects WHERE name = v_path) = 1,
        'and can open the file');
    PERFORM tests.ok((SELECT COUNT(*) FROM public.app_notifications WHERE kind = 'message') = 2,
        'and is told about it like about any message');

    PERFORM tests.as_user('ovoz_c');
    PERFORM tests.ok(
        (SELECT COUNT(*) FROM public.messages) = 0 AND (SELECT COUNT(*) FROM storage.objects) = 0,
        'another pair sees neither the message nor the file');

    PERFORM tests.as_admin();
    PERFORM tests.ok(
        (SELECT allowed_mime_types @> ARRAY['image/jpeg', 'video/mp4', 'audio/mp4'] AND NOT public
                AND cardinality(allowed_mime_types) = (SELECT COUNT(DISTINCT t) FROM unnest(allowed_mime_types) AS t)
         FROM storage.buckets WHERE id = 'chat-attachments'),
        'the private folder takes sound besides pictures, each type once');
END;
$$;
