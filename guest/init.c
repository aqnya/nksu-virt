// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * Minimal PID 1 for the nksu-virt QEMU smoke test.
 *
 * Mounts proc/sys/devtmpfs, loads /nksu.ko from a child process (so the module
 * takes its late-load path instead of the Android first-stage path), checks
 * /proc/modules, dumps the kernel log and powers the machine off.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/reboot.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <unistd.h>

static void setup_console(void)
{
	int fd = open("/dev/console", O_RDWR | O_CLOEXEC);

	if (fd >= 0) {
		dup2(fd, STDOUT_FILENO);
		dup2(fd, STDERR_FILENO);
		if (fd > STDERR_FILENO)
			close(fd);
	}
	setvbuf(stdout, NULL, _IONBF, 0);
	setvbuf(stderr, NULL, _IONBF, 0);
}

static void print_file(const char *path, const char *label)
{
	char buf[4096];
	char last = '\n';
	int fd = open(path, O_RDONLY | O_CLOEXEC);
	ssize_t n;

	printf("--- %s ---\n", label);
	if (fd < 0) {
		printf("open(%s) failed: %s\n", path, strerror(errno));
		return;
	}
	while ((n = read(fd, buf, sizeof(buf))) > 0) {
		fwrite(buf, 1, (size_t)n, stdout);
		last = buf[n - 1];
	}
	if (n < 0 && errno != EAGAIN)
		printf("read(%s) failed: %s\n", path, strerror(errno));
	close(fd);
	if (last != '\n')
		putchar('\n');
}

static int load_module(const char *path)
{
	int pipefd[2];
	int err = 0;
	pid_t pid;
	ssize_t n;
	int status;

	if (pipe(pipefd) != 0)
		return errno;

	pid = fork();
	if (pid < 0) {
		err = errno;
		close(pipefd[0]);
		close(pipefd[1]);
		return err;
	}

	if (pid == 0) {
		int fd;

		close(pipefd[0]);
		fd = open(path, O_RDONLY | O_CLOEXEC);
		if (fd < 0) {
			err = errno;
		} else {
			if (syscall(SYS_finit_module, fd, "", 0) != 0)
				err = errno;
			close(fd);
		}
		if (write(pipefd[1], &err, sizeof(err)) < 0)
			_exit(1);
		_exit(0);
	}

	close(pipefd[1]);
	n = read(pipefd[0], &err, sizeof(err));
	close(pipefd[0]);
	waitpid(pid, &status, 0);
	if (n != (ssize_t)sizeof(err))
		return EIO;
	return err;
}

static int module_is_loaded(const char *name)
{
	char line[1024];
	size_t len = strlen(name);
	FILE *fp = fopen("/proc/modules", "r");

	if (!fp)
		return 0;
	while (fgets(line, sizeof(line), fp)) {
		if (strncmp(line, name, len) == 0 &&
		    (line[len] == ' ' || line[len] == '\t')) {
			fclose(fp);
			return 1;
		}
	}
	fclose(fp);
	return 0;
}

static void dump_kmsg(void)
{
	char buf[4096];
	int fd = open("/dev/kmsg", O_RDONLY | O_NONBLOCK | O_CLOEXEC);
	int count = 0;

	if (fd < 0) {
		printf("open(/dev/kmsg) failed: %s\n", strerror(errno));
		return;
	}
	while (count++ < 2000) {
		ssize_t n = read(fd, buf, sizeof(buf) - 1);

		if (n <= 0)
			break;
		buf[n] = '\0';
		fputs(buf, stdout);
	}
	close(fd);
}

int main(void)
{
	struct utsname uts;
	int err;
	int loaded;

	mkdir("/proc", 0755);
	mkdir("/sys", 0755);
	mkdir("/dev", 0755);
	mount("proc", "/proc", "proc", 0, NULL);
	mount("sysfs", "/sys", "sysfs", 0, NULL);
	mount("devtmpfs", "/dev", "devtmpfs", 0, NULL);
	setup_console();

	printf("\n=== nksu-virt init ===\n");
	if (uname(&uts) == 0)
		printf("uname: %s %s %s %s\n", uts.sysname, uts.release, uts.version,
		       uts.machine);
	else
		printf("uname failed: %s\n", strerror(errno));

	print_file("/proc/cmdline", "cmdline");

	err = load_module("/nksu.ko");
	if (err)
		printf("finit_module(/nksu.ko) failed: errno=%d (%s)\n", err,
		       strerror(err));
	else
		printf("finit_module(/nksu.ko) succeeded\n");

	sleep(1);
	loaded = module_is_loaded("nksu");
	printf("module nksu loaded: %s\n", loaded ? "yes" : "no");
	print_file("/proc/modules", "modules");
	printf("--- dmesg ---\n");
	dump_kmsg();
	printf("--- dmesg end ---\n");

	if (!err && loaded)
		printf("NKSU_VIRT_SMOKE_PASS\n");
	else
		printf("NKSU_VIRT_SMOKE_FAIL\n");
	fflush(stdout);

	sync();
	syscall(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2,
		LINUX_REBOOT_CMD_POWER_OFF, NULL);
	for (;;)
		pause();
	return 0;
}
