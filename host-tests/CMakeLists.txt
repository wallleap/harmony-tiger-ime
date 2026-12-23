cmake_minimum_required(VERSION 3.16)
project(tiger_ime_host_tests LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(TIGIRL_CORE "${CMAKE_CURRENT_SOURCE_DIR}/../entry/src/main/cpp/tigirl")
set(NATIVE_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../entry/src/main/cpp")

add_library(tigirl_core STATIC
    ${NATIVE_ROOT}/ime_bridge.cpp
    ${NATIVE_ROOT}/traditional_chinese.cpp
    ${TIGIRL_CORE}/AddWord.cpp
    ${TIGIRL_CORE}/CandidatePresentation.cpp
    ${TIGIRL_CORE}/Dictionary.cpp
    ${TIGIRL_CORE}/DynamicText.cpp
    ${TIGIRL_CORE}/Engine.cpp
    ${TIGIRL_CORE}/Lexicon.cpp
    ${TIGIRL_CORE}/LexiconDecode.cpp
    ${TIGIRL_CORE}/LexiconDirectory.cpp
    ${TIGIRL_CORE}/LexiconFile.cpp
    ${TIGIRL_CORE}/LexiconImport.cpp
    ${TIGIRL_CORE}/LexiconOrder.cpp
    ${TIGIRL_CORE}/LexiconSerialize.cpp
    ${TIGIRL_CORE}/SelectionKeys.cpp
    ${TIGIRL_CORE}/SentenceAutoCommit.cpp
    ${TIGIRL_CORE}/SentenceCharacterRanks.cpp
    ${TIGIRL_CORE}/SentenceDecoder.cpp
    ${TIGIRL_CORE}/SentenceFivegram.cpp
    ${TIGIRL_CORE}/SentenceLexicon.cpp
    ${TIGIRL_CORE}/SentenceNgram.cpp
    ${TIGIRL_CORE}/SentenceSession.cpp
    ${TIGIRL_CORE}/SentenceSettings.cpp
    ${TIGIRL_CORE}/Text.cpp
    ${TIGIRL_CORE}/UppercaseText.cpp
    ${TIGIRL_CORE}/UserStore.cpp
)
target_include_directories(tigirl_core PUBLIC "${TIGIRL_CORE}" "${NATIVE_ROOT}")
target_link_libraries(tigirl_core PUBLIC z)

add_executable(tiger_core_tests core_tests.cpp)
target_link_libraries(tiger_core_tests PRIVATE tigirl_core)

add_executable(tiger_traditional_tests traditional_tests.cpp)
target_link_libraries(tiger_traditional_tests PRIVATE tigirl_core)

add_executable(tiger_data_build tiger_data_build.cpp)
target_link_libraries(tiger_data_build PRIVATE tigirl_core)

enable_testing()
add_test(NAME tiger_core_tests COMMAND tiger_core_tests)
add_test(NAME tiger_traditional_tests COMMAND tiger_traditional_tests)

