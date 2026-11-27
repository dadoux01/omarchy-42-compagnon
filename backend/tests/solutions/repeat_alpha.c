#include <unistd.h>

int	main(int ac, char **av)
{
	int	i;
	int	n;

	i = 0;
	while (ac == 2 && av[1][i])
	{
		n = 1;
		if (av[1][i] >= 'a' && av[1][i] <= 'z')
			n = av[1][i] - 'a' + 1;
		else if (av[1][i] >= 'A' && av[1][i] <= 'Z')
			n = av[1][i] - 'A' + 1;
		while (n-- > 0)
			write(1, &av[1][i], 1);
		i++;
	}
	write(1, "\n", 1);
	return (0);
}
