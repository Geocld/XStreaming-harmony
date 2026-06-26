import React from 'react';
import {StyleSheet, View, TouchableOpacity} from 'react-native';
import {Text, Icon, Card} from 'react-native-paper';

type Props = {
  title: string;
  icon?: string;
  iconNode?: React.ReactNode;
  color: string;
  onPress: () => {};
};

const HomeItem: React.FC<Props> = ({title, icon, iconNode, color, onPress}) => {
  const handlePress = () => {
    onPress && onPress();
  };

  return (
    <TouchableOpacity
      onPress={handlePress}
      activeOpacity={0.6}
      accessible={true}
      accessibilityRole="button"
      accessibilityLabel={title}
      style={styles.pressable}>
      <Card style={styles.card}>
        <Card.Content>
          <View style={styles.cardTop}>
            {iconNode ||
              (icon ? <Icon source={icon} color={color} size={40} /> : null)}
          </View>
          <View>
            <Text variant="labelLarge" style={{color, textAlign: 'center'}}>
              {title}
            </Text>
          </View>
        </Card.Content>
      </Card>
    </TouchableOpacity>
  );
};

const styles = StyleSheet.create({
  pressable: {
    borderRadius: 8,
  },
  card: {
    elevation: 2,
    borderRadius: 8,
  },
  cardTop: {
    alignContent: 'center',
    alignItems: 'center',
    paddingBottom: 10,
  },
});

export default HomeItem;
