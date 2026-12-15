#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

#include <thapi.h>

/* Reproducer: the parent starts a region, forks, and stops it. Print the pids
 * and compare them with the `vpid` of the region events in the trace. */

int main(void) {
  thapi_start();
  pid_t pid = fork();
  if (pid == 0) {
    thapi_stop();
    thapi_start();
    _exit(0);
  }
  waitpid(pid, NULL, 0);
  thapi_stop();
  printf("parent=%d child=%d\n", (int)getpid(), (int)pid);
  return 0;
}
