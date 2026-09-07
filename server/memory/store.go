// Package memory 提供库元数据镜像与行为日志的 SQLite 存储。
// 所有工具只在此镜像上工作，绝不接触音频文件/路径。
package memory

import (
	"context"
	"database/sql"
	_ "embed"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	_ "modernc.org/sqlite" // 纯 Go SQLite 驱动，免 CGO
)

//go:embed schema.sql
var schemaSQL string

// Song 是曲库元数据镜像的一行。
// **绝不包含 path 字段**——音频路径不出本机。
type Song struct {
	ID           string `json:"id"`
	Title        string `json:"title"`
	Artist       string `json:"artist"`
	Album        string `json:"album"`
	AlbumArtist  string `json:"albumArtist"`
	DurationMs   int    `json:"durationMs"`
	TrackNumber  int    `json:"trackNumber"`
	Year         int    `json:"year"`
	CoverURI     string `json:"coverUri"`
}

// BehaviorLog 对齐 shared-contracts §1 的行为日志结构。
type BehaviorLog struct {
	ID         string           `json:"id"`
	SongID     string           `json:"songId"`
	Action     string           `json:"action"`
	PositionMs int              `json:"positionMs"`
	Ts         int64            `json:"ts"`
	Context    *BehaviorContext  `json:"context,omitempty"`
}

// BehaviorContext 对齐 shared-contracts §1 的 context 字段。
type BehaviorContext struct {
	Source     string `json:"source,omitempty"`
	HourOfDay  int    `json:"hourOfDay,omitempty"`
	IsShuffle  bool   `json:"isShuffle,omitempty"`
}

// UserPrefProfile 对齐 shared-contracts §1 的派生画像。
type UserPrefProfile struct {
	TopArtists  []string   `json:"topArtists"`
	TopGenres   []string   `json:"topGenres"`
	ActiveHours []int      `json:"activeHours"`
	MoodVector  MoodVector `json:"moodVector"`
	UpdatedAt  int64      `json:"updatedAt"`
}

// MoodVector 对齐 shared-contracts §1 的情绪向量。
type MoodVector struct {
	Energy  float64 `json:"energy"`
	Valence float64 `json:"valence"`
}

// Store 是 SQLite 存储句柄。
type Store struct {
	db *sql.DB
}

// Open 打开（必要时创建）数据库文件，并初始化 schema。
// dbPath 如 "./data/library.db"，父目录会被自动创建。
func Open(dbPath string) (*Store, error) {
	if dbPath == "" {
		dbPath = "./data/library.db"
	}
	if dir := filepath.Dir(dbPath); dir != "" && dir != "." {
		if err := os.MkdirAll(dir, 0o755); err != nil {
			return nil, fmt.Errorf("create db dir %q: %w", dir, err)
		}
	}
	dsn := "file:" + dbPath + "?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)"
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("open sqlite %q: %w", dbPath, err)
	}
	// 单连接写更稳，避免 WAL 下不必要的锁竞争
	db.SetMaxOpenConns(1)
	if _, err := db.Exec(schemaSQL); err != nil {
		db.Close()
		return nil, fmt.Errorf("apply schema: %w", err)
	}
	return &Store{db: db}, nil
}

// Close 关闭数据库。
func (s *Store) Close() error {
	if s == nil || s.db == nil {
		return nil
	}
	return s.db.Close()
}

// UpsertSongs 批量插入/更新歌曲元数据。返回 upsert 的行数。
// **不接受 path 字段**——传入的 Song 结构不含 path，从源头杜绝音频路径入库。
func (s *Store) UpsertSongs(songs []Song) (int, error) {
	if len(songs) == 0 {
		return 0, nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	stmt, err := tx.PrepareContext(ctx, `INSERT INTO songs(id, title, artist, album, album_artist, duration_ms, track_number, year, cover_uri)
VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO UPDATE SET
  title=excluded.title, artist=excluded.artist, album=excluded.album,
  album_artist=excluded.album_artist, duration_ms=excluded.duration_ms,
  track_number=excluded.track_number, year=excluded.year, cover_uri=excluded.cover_uri`)
	if err != nil {
		return 0, err
	}
	defer stmt.Close()
	n := 0
	for _, sg := range songs {
		if sg.ID == "" {
			continue
		}
		if _, err := stmt.ExecContext(ctx, sg.ID, sg.Title, sg.Artist, sg.Album, sg.AlbumArtist,
			sg.DurationMs, sg.TrackNumber, sg.Year, sg.CoverURI); err != nil {
			return n, fmt.Errorf("upsert song %q: %w", sg.ID, err)
		}
		n++
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return n, nil
}

// DeleteSongs 按 id 删除歌曲，返回删除的行数。
func (s *Store) DeleteSongs(ids []string) (int, error) {
	if len(ids) == 0 {
		return 0, nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	stmt, err := tx.PrepareContext(ctx, `DELETE FROM songs WHERE id = ?`)
	if err != nil {
		return 0, err
	}
	defer stmt.Close()
	n := 0
	for _, id := range ids {
		if id == "" {
			continue
		}
		res, err := stmt.ExecContext(ctx, id)
		if err != nil {
			return n, err
		}
		if c, _ := res.RowsAffected(); c > 0 {
			n++
		}
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return n, nil
}

// InsertBehavior 插入一条行为日志。
func (s *Store) InsertBehavior(log BehaviorLog) error {
	if log.ID == "" {
		log.ID = randID()
	}
	if log.Ts == 0 {
		log.Ts = time.Now().UnixMilli()
	}
	hour := 0
	source := ""
	shuffle := false
	if log.Context != nil {
		hour = log.Context.HourOfDay
		source = log.Context.Source
		shuffle = log.Context.IsShuffle
	}
	if hour == 0 && log.Ts > 0 {
		hour = time.UnixMilli(log.Ts).Hour()
	}
	_, err := s.db.Exec(`INSERT INTO behavior_logs(id, song_id, action, position_ms, ts, source, hour_of_day, is_shuffle)
VALUES(?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO NOTHING`,
		log.ID, log.SongID, log.Action, log.PositionMs, log.Ts, source, hour, boolToInt(shuffle))
	if err != nil {
		return fmt.Errorf("insert behavior: %w", err)
	}
	return nil
}

// InsertBehaviors 批量插入行为日志。返回成功条数。
func (s *Store) InsertBehaviors(logs []BehaviorLog) (int, error) {
	if len(logs) == 0 {
		return 0, nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	stmt, err := tx.PrepareContext(ctx, `INSERT INTO behavior_logs(id, song_id, action, position_ms, ts, source, hour_of_day, is_shuffle)
VALUES(?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(id) DO NOTHING`)
	if err != nil {
		return 0, err
	}
	defer stmt.Close()
	n := 0
	for _, log := range logs {
		if log.ID == "" {
			log.ID = randID()
		}
		if log.Ts == 0 {
			log.Ts = time.Now().UnixMilli()
		}
		hour := 0
		source := ""
		shuffle := false
		if log.Context != nil {
			hour = log.Context.HourOfDay
			source = log.Context.Source
			shuffle = log.Context.IsShuffle
		}
		if hour == 0 && log.Ts > 0 {
			hour = time.UnixMilli(log.Ts).Hour()
		}
		if _, err := stmt.ExecContext(ctx, log.ID, log.SongID, log.Action, log.PositionMs, log.Ts, source, hour, boolToInt(shuffle)); err != nil {
			return n, err
		}
		n++
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return n, nil
}

// QuerySongs 在曲库元数据镜像中模糊搜索 title/artist/album。空 query 时返回最近的 N 首。
func (s *Store) QuerySongs(query string, limit int) ([]Song, error) {
	if limit <= 0 {
		limit = 20
	}
	if query == "" {
		return s.RecentSongs(limit)
	}
	like := "%" + query + "%"
	rows, err := s.db.Query(`SELECT id, title, artist, album, album_artist, duration_ms, track_number, year, cover_uri
FROM songs
WHERE title LIKE ? OR artist LIKE ? OR album LIKE ? OR album_artist LIKE ?
ORDER BY title ASC
LIMIT ?`, like, like, like, like, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanSongs(rows)
}

// RecentSongs 返回最近插入/更新的 N 首歌（按 rowid desc 模拟"最近"）。
func (s *Store) RecentSongs(limit int) ([]Song, error) {
	if limit <= 0 {
		limit = 20
	}
	rows, err := s.db.Query(`SELECT id, title, artist, album, album_artist, duration_ms, track_number, year, cover_uri
FROM songs
ORDER BY rowid DESC
LIMIT ?`, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanSongs(rows)
}

// SongsByArtists 按 artist 列表取歌（用于 recommend）。空列表返回 nil。
func (s *Store) SongsByArtists(artists []string, limit int) ([]Song, error) {
	if len(artists) == 0 {
		return nil, nil
	}
	if limit <= 0 {
		limit = 20
	}
	// 构造 IN (?,?,...) 占位
	ph := make([]string, len(artists))
	args := make([]any, 0, len(artists)+1)
	for i, a := range artists {
		ph[i] = "?"
		args = append(args, a)
	}
	args = append(args, limit)
	q := `SELECT id, title, artist, album, album_artist, duration_ms, track_number, year, cover_uri
FROM songs
WHERE artist IN (` + strings.Join(ph, ",") + `)
ORDER BY rowid DESC
LIMIT ?`
	rows, err := s.db.Query(q, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanSongs(rows)
}

// AnalyzePrefs 读行为日志派生 UserPrefProfile。
// - topArtists: 按 (play/complete 行为 join songs) 取出现次数最多的前 5 艺人
// - topGenres: 由 artist 简单映射（MVP 容许为空数组）
// - activeHours: 行为日志 hour_of_day 直方图 top 3
// - moodVector: energy 来自 play/complete 比例；valence 来自 fav/总行为比例
func (s *Store) AnalyzePrefs() (*UserPrefProfile, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	// topArtists
	rows, err := s.db.QueryContext(ctx, `SELECT s.artist, COUNT(*) c
FROM behavior_logs b
JOIN songs s ON s.id = b.song_id
WHERE b.action IN ('play', 'complete') AND s.artist != ''
GROUP BY s.artist
ORDER BY c DESC
LIMIT 5`)
	if err != nil {
		return nil, fmt.Errorf("analyze topArtists: %w", err)
	}
	var topArtists []string
	for rows.Next() {
		var a string
		var c int
		if err := rows.Scan(&a, &c); err != nil {
			rows.Close()
			return nil, err
		}
		topArtists = append(topArtists, a)
	}
	rows.Close()

	// activeHours
	rows, err = s.db.QueryContext(ctx, `SELECT hour_of_day, COUNT(*) c
FROM behavior_logs
GROUP BY hour_of_day
ORDER BY c DESC
LIMIT 3`)
	if err != nil {
		return nil, fmt.Errorf("analyze activeHours: %w", err)
	}
	type hc struct {
		hour int
		c    int
	}
	var hours []hc
	for rows.Next() {
		var h hc
		if err := rows.Scan(&h.hour, &h.c); err != nil {
			rows.Close()
			return nil, err
		}
		hours = append(hours, h)
	}
	rows.Close()
	sort.Slice(hours, func(i, j int) bool { return hours[i].hour < hours[j].hour })
	activeHours := []int{}
	for _, h := range hours {
		activeHours = append(activeHours, h.hour)
	}

	// moodVector
	var total, playCount, favCount int
	if err := s.db.QueryRowContext(ctx, `SELECT COUNT(*), 
		COALESCE(SUM(CASE WHEN action IN ('play','complete') THEN 1 ELSE 0 END), 0),
		COALESCE(SUM(CASE WHEN action = 'fav' THEN 1 ELSE 0 END), 0)
		FROM behavior_logs`).Scan(&total, &playCount, &favCount); err != nil {
		return nil, fmt.Errorf("analyze moodVector: %w", err)
	}
	energy := 0.0
	valence := 0.0
	if total > 0 {
		energy = float64(playCount) / float64(total)
		valence = float64(favCount) / float64(total)
	}

	return &UserPrefProfile{
		TopArtists:  defaultStrs(topArtists),
		TopGenres:   []string{},
		ActiveHours: activeHours,
		MoodVector: MoodVector{
			Energy:  round2(energy),
			Valence: round2(valence),
		},
		UpdatedAt: time.Now().UnixMilli(),
	}, nil
}

func scanSongs(rows *sql.Rows) ([]Song, error) {
	var out []Song
	for rows.Next() {
		var s Song
		if err := rows.Scan(&s.ID, &s.Title, &s.Artist, &s.Album, &s.AlbumArtist,
			&s.DurationMs, &s.TrackNumber, &s.Year, &s.CoverURI); err != nil {
			return nil, err
		}
		out = append(out, s)
	}
	return out, rows.Err()
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}

func defaultStrs(s []string) []string {
	if s == nil {
		return []string{}
	}
	return s
}

func round2(f float64) float64 {
	return float64(int(f*100+0.5)) / 100.0
}

// randID 生成一个简易唯一 id（时间戳 + 计数）。
var idCounter int64

func randID() string {
	// 简单基于纳秒即可，行为日志 id 不要求全局唯一性高
	return fmt.Sprintf("bl-%d-%d", time.Now().UnixNano(), nextCounter())
}

func nextCounter() int64 {
	// 不强求原子性，单进程内并发概率低；行为日志 id 冲突会被 ON CONFLICT 忽略
	idCounter++
	return idCounter
}
