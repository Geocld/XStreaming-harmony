codegen生成需进行如下操作：

cd ./TurboModules/RTNXal/
npm pack
cd ../..
npm i file:./TurboModules/RTNXal/rtn-xal-1.0.0.tgz
npm run codegen

将生成的
harmony/entry/oh_modules/@rnoh/react-native-openharmony/generated/turboModules/RTNXal.ts
harmony/entry/src/main/cpp/generated/RTNXal.cpp
复制到鸿蒙项目中