-- 库元数据镜像 + 行为日志表结构
-- 重要：songs 表绝不存储 path 字段（音频路径绝不进网络/绝不进模型）

CREATE TABLE IF NOT EXISTS songs (
    id            TEXT PRIMARY KEY,
    title         TEXT NOT NULL DEFAULT '',
    artist        TEXT NOT NULL DEFAULT '',
    album         TEXT NOT NULL DEFAULT '',
    album_artist  TEXT NOT NULL DEFAULT '',
    duration_ms  INTEGER NOT NULL DEFAULT 0,
    track_number INTEGER NOT NULL DEFAULT 0,
    year          INTEGER NOT NULL DEFAULT 0,
    cover_uri     TEXT NOT NULL DEFAULT ''
);

CREATE INDEX IF NOT EXISTS idx_songs_artist ON songs(artist);
CREATE INDEX IF NOT EXISTS idx_songs_album  ON songs(album);

CREATE TABLE IF NOT EXISTS behavior_logs (
    id            TEXT PRIMARY KEY,
    song_id       TEXT NOT NULL DEFAULT '',
    action        TEXT NOT NULL DEFAULT '',
    position_ms   INTEGER NOT NULL DEFAULT 0,
    ts            INTEGER NOT NULL DEFAULT 0,
    source        TEXT NOT NULL DEFAULT '',
    hour_of_day   INTEGER NOT NULL DEFAULT 0,
    is_shuffle    INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX IF NOT EXISTS idx_behavior_song ON behavior_logs(song_id);
CREATE INDEX IF NOT EXISTS idx_behavior_ts   ON behavior_logs(ts);
CREATE INDEX IF NOT EXISTS idx_behavior_action ON behavior_logs(action);
