#include <unistd.h>

int	main(int ac, char **av)
{
	int	i;
	int	first;

	i = 0;
	first = 1;
	while (ac == 2 && av[1][i])
	{
		while (av[1][i] == ' ' || av[1][i] == '\t')
			i++;
		if (!av[1][i])
			break ;
		if (!first)
			write(1, " ", 1);
		first = 0;
		while (av[1][i] && av[1][i] != ' ' && av[1][i] != '\t')
			write(1, &av[1][i++], 1);
	}
	write(1, "\n", 1);
	return (0);
}
