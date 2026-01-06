"""
上传bag数据到Hugging Face的脚本
用法: python upload_to_huggingface.py --repo_id your-username/dataset-name
"""

import os
import argparse
from huggingface_hub import HfApi, create_repo, login
from pathlib import Path

def upload_bag_data(repo_id, data_path, token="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"):
    """
    上传bag数据到Hugging Face

    Args:
        repo_id: Hugging Face数据集ID (格式: username/dataset-name)
        data_path: bag文件所在路径
        token: Hugging Face token (可选，如果已登录则不需要)
    """
    print(f"🚀 开始上传bag数据到 {repo_id}")
    print(f"📁 数据路径: {data_path}")

    # 登录Hugging Face
    if token:
        login(token=token)
        print("✅ 已使用token登录")
    else:
        print("ℹ️  使用已保存的登录信息")

    # 初始化API
    api = HfApi()

    # 创建数据集仓库（如果不存在）
    try:
        create_repo(repo_id=repo_id, repo_type="dataset", exist_ok=True)
        print(f"✅ 数据集仓库已创建/确认: https://huggingface.co/datasets/{repo_id}")
    except Exception as e:
        print(f"⚠️  创建仓库时出现问题: {e}")
        print("   如果仓库已存在，这是正常的")

    # 检查数据路径
    data_path = Path(data_path)
    if not data_path.exists():
        raise FileNotFoundError(f"数据路径不存在: {data_path}")

    bag_files = list(data_path.glob("*.bag"))
    print(f"📦 找到 {len(bag_files)} 个bag文件")

    if len(bag_files) == 0:
        raise ValueError("未找到任何.bag文件！")

    # 上传文件夹
    print("\n📤 开始上传文件...")
    print("⏳ 这可能需要较长时间，请耐心等待...")
    print("💡 上传使用Git LFS，支持大文件")

    try:
        # 上传整个文件夹
        api.upload_folder(
            folder_path=str(data_path),
            repo_id=repo_id,
            repo_type="dataset",
            commit_message="Upload bag data files",
            # 允许大文件，自动使用LFS
            allow_patterns="*.bag"
        )
        print("\n✅ 上传完成！")
        print(f"🔗 查看数据集: https://huggingface.co/datasets/{repo_id}")

    except Exception as e:
        print(f"\n❌ 上传失败: {e}")
        print("\n📝 建议:")
        print("1. 检查网络连接")
        print("2. 确认token权限（需要写入权限）")
        print("3. 如果文件太大，可以考虑分批上传")
        raise

def main():
    parser = argparse.ArgumentParser(description="上传bag数据到Hugging Face")
    parser.add_argument(
        "--repo_id",
        type=str,
        required=True,
        help="Hugging Face数据集ID (格式: username/dataset-name)"
    )
    parser.add_argument(
        "--data_path",
        type=str,
        default="/home/zeno-yifan/NPM-Project/NPM-Ros/piper_ros/data_collect/sweep_to_E",
        help="bag文件所在path"
    )
    parser.add_argument(
        "--token",
        type=str,
        default=None,
        help="Hugging Face token (可选，如果已通过huggingface-cli login登录)"
    )

    args = parser.parse_args()

    upload_bag_data(
        repo_id=args.repo_id,
        data_path=args.data_path,
        token=args.token
    )

if __name__ == "__main__":
    main()
