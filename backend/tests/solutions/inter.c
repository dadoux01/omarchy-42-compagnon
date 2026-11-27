#include <unistd.h>

int	main(int ac, char **av)
{
	int	seen[256];
	int	in2[256];
	int	i;

	i = 0;
	while (i < 256)
	{
		seen[i] = 0;
		in2[i++] = 0;
	}
	if (ac == 3)
	{
		i = 0;
		while (av[2][i])
			in2[(unsigned char)av[2][i++]] = 1;
		i = 0;
		while (av[1][i])
		{
			if (in2[(unsigned char)av[1][i]] && !seen[(unsigned char)av[1][i]])
			{
				seen[(unsigned char)av[1][i]] = 1;
				write(1, &av[1][i], 1);
			}
			i++;
		}
	}
	write(1, "\n", 1);
	return (0);
}
