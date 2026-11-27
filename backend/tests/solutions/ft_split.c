#include <stdlib.h>

static int	is_sep(char c)
{
	return (c == ' ' || c == '\t' || c == '\n');
}

static char	*dup_word(char *s, int len)
{
	char	*w;
	int		i;

	w = malloc(len + 1);
	if (!w)
		return (NULL);
	i = -1;
	while (++i < len)
		w[i] = s[i];
	w[len] = '\0';
	return (w);
}

char	**ft_split(char *str)
{
	char	**out;
	int		count;
	int		i;
	int		len;

	count = 0;
	i = 0;
	while (str[i])
	{
		while (is_sep(str[i]))
			i++;
		if (str[i])
			count++;
		while (str[i] && !is_sep(str[i]))
			i++;
	}
	out = malloc(sizeof(char *) * (count + 1));
	if (!out)
		return (NULL);
	count = 0;
	while (*str)
	{
		while (is_sep(*str))
			str++;
		len = 0;
		while (str[len] && !is_sep(str[len]))
			len++;
		if (len)
			out[count++] = dup_word(str, len);
		str += len;
	}
	out[count] = NULL;
	return (out);
}
