/* Exercise the existing Linux loader and libc across preview deployments. */
#include <stdio.h>

int main(void)
{
    return puts("Quartz native preview smoke test") == EOF;
}
