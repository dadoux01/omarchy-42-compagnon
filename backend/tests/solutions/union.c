#include <unistd.h>

static void	put_new(char *s, int *seen)
{
	while (*s)
	{
		if (!seen[(unsigned char)*s])
		{
			seen[(unsigned char)*s] = 1;
			write(1, s, 1);
		}
		s++;
	}
}

int	main(int ac, char **av)
{
	int	seen[256];
	int	i;

	i = 0;
	while (i < 256)
		seen[i++] = 0;
	if (ac == 3)
	{
		put_new(av[1], seen);
		put_new(av[2], seen);
	}
	write(1, "\n", 1);
	return (0);
}
