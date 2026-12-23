cmake_minimum_required(VERSION 3.16.0)
project(tiger_ime)

set(NATIVERENDER_ROOT_PATH "${CMAKE_CURRENT_SOURCE_DIR}")
set(TIGIRL_CORE "${NATIVERENDER_ROOT_PATH}/tigirl")

include_directories(
    ${NATIVERENDER_ROOT_PATH}
    ${TIGIRL_CORE}
)

add_library(tiger_ime SHARED
    napi_init.cpp
    ime_bridge.cpp
    traditional_chinese.cpp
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
target_compile_features(tiger_ime PRIVATE cxx_std_20)
target_link_libraries(tiger_ime PUBLIC libace_napi.z.so z)

