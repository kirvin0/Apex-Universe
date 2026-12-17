//go:build migration

// Optional one-time upgrade for the last two Windows releases whose embedded
// workers can only download a whole EXE. Not included in the game worker.
package main

import (
	"context"
	"crypto/sha256"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"syscall"
	"unsafe"
)

var previous = map[string]string{
	"67b01871c176b01f75c8b7a1648ce049ab07ef957ddec51ace04513c3238c08c": "4be687552a6f1766e6c0e5fde4497ef26d9a288d",
	"d767624676ed32ada57332e3fc12b8801861f6a007c3f1d2b3814e37b686727b": "4bc6ae29a53168183a63cea2c4de1a52834081f2",
}

func dialog(text string, style uintptr) bool {
	title, _ := syscall.UTF16PtrFromString("APEX Grand Prix")
	message, _ := syscall.UTF16PtrFromString(text)
	result, _, _ := syscall.NewLazyDLL("user32.dll").NewProc("MessageBoxW").Call(0, uintptr(unsafe.Pointer(message)), uintptr(unsafe.Pointer(title)), style)
	return result == 6 // IDYES
}

func oldRevision(path string) string {
	info, err := os.Lstat(path)
	if err != nil || !info.Mode().IsRegular() || info.Size() < 1_000_000 || info.Size() > 2<<30 {
		return ""
	}
	file, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer file.Close()
	h := sha256.New()
	if _, err = io.Copy(h, file); err != nil {
		return ""
	}
	return previous[fmt.Sprintf("%x", h.Sum(nil))]
}

func migrationStatus(r report) {
	switch r.State {
	case "scanning":
		fmt.Println("Сравниваем файлы…")
	case "building":
		fmt.Println("Копируем совпадающие части игры…")
	case "downloading":
		fmt.Printf("\rЗагружено %d %%   ", r.Percent)
	case "verifying":
		fmt.Println("\nПроверяем обновление…")
	}
}

func main() {
	kernel.NewProc("SetConsoleOutputCP").Call(65001)
	fmt.Println("APEX Grand Prix   ·   Проверяем установленную игру…")
	exe, err := os.Executable()
	if err != nil {
		return
	}
	game := filepath.Join(filepath.Dir(exe), assetName)
	if _, err = os.Lstat(game); os.IsNotExist(err) && filepath.IsAbs(os.Getenv("LOCALAPPDATA")) {
		game = filepath.Join(os.Getenv("LOCALAPPDATA"), "Programs", "APEX Grand Prix", assetName)
	}
	revision := oldRevision(game)
	if revision == "" {
		dialog("Для перехода с версий 1.5.17 и 1.5.18 поместите эту программу рядом с оригинальным APEXGrandPrix.exe. В новых версиях нажмите «Обновить» в самой игре.", 0x40)
		return
	}
	lock := lockGame(game)
	if lock == 0 {
		dialog("Закройте игру и снова откройте программу обновления.", 0x30)
		return
	}
	defer syscall.CloseHandle(lock)
	folder, err := os.MkdirTemp("", "apex-upgrade-")
	if err != nil {
		dialog("Не удалось создать временную папку.", 0x30)
		return
	}
	defer os.RemoveAll(folder)
	s := &session{current: revision, game: game, folder: folder, feed: productionFeed(), notify: migrationStatus}
	ctx := context.Background()
	s.refresh(ctx, false)
	if s.state != "available" {
		dialog("Сейчас обновление недоступно. Попробуйте позже. Установленная игра сохранена.", 0x30)
		return
	}
	if !dialog(fmt.Sprintf("Обновить APEX Grand Prix до %s?\n\nСкачать %.2f МБ из %.0f МБ.\n\n%s\n\nЗакройте игру перед обновлением.", s.offered.Version, float64(s.downloadSize())/1e6, float64(s.offered.Size)/1e6, game), 0x124) {
		return
	}
	s.refresh(ctx, true)
	if s.candidate != "" {
		defer os.Remove(s.candidate)
	}
	if s.state != "ready" || oldRevision(game) != revision || s.activate(false, swap, launch) != nil {
		dialog("Обновление не завершено. Закройте игру, проверьте подключение и свободное место в папке игры. Повторите попытку.", 0x30)
		return
	}
	dialog("Установлена версия "+s.offered.Version+". Откройте игру как обычно. Следующие обновления доступны в главном меню.", 0x40)
}
