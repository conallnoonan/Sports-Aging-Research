library(ggplot2)

ggplot(grouped, aes(x = age, y = median_ops)) +
  geom_smooth() +
  geom_point() +
  labs(title = "Median Value by Age", x = "Age", y = "Median Value") +
  theme_minimal()

ggplot(data = grouped, aes(x = age, y = median_ops)) +
  geom_smooth(data = american_born) +
  geom_smooth(data = foreign_born) +
  geom_point(data = american_born) +
  geom_point(data = foreign_born) +
  labs(title = "Median Value by Age", x = "Age", y = "Median Value") +
  theme_minimal()
