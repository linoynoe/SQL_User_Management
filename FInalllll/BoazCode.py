import mysql.connector
import json

def connect_db():
    """Creates a connection to the MySQL database."""
    return mysql.connector.connect(
        host="localhost",
        user="root",
        password="Ln1412",
        database="UserManagementDB"
    )

def show_user_permissions(username):
    """Fetch and display the user's current permissions before making changes."""
    conn = connect_db()
    cursor = conn.cursor()

    try:
        print(f"🔍 Fetching permissions for user '{username}'...")
        cursor.callproc('ShowUserGrants', (username,))
        
        for result in cursor.stored_results():
            for row in result.fetchall():
                print(f"✅ {row[0]}")  # Displaying the granted permissions

    except mysql.connector.Error as e:
        print(f"❌ MySQL Error: {e}")

    finally:
        cursor.close()
        conn.close()

def create_or_manage_user(username, password, action_type):
    """Creates a new user or updates an existing user's password."""
    conn = connect_db()
    cursor = conn.cursor()

    try:
        cursor.callproc('ManageUser', (username, password, 'localhost', action_type))

        for result in cursor.stored_results():
            message = result.fetchone()[0]
            print(f"✅ {message}")

        conn.commit()

    except mysql.connector.Error as e:
        if "45000" in str(e):  # Handling custom SQL errors
            if "User does not exist" in str(e):
                print(f"❌ Error: User '{username}' does not exist, cannot change password.")
            elif "User already exists" in str(e):
                print(f"❌ Error: User '{username}' already exists. Please choose a different username.")
            else:
                print(f"❌ {e}")
        else:
            print(f"❌ MySQL Error: {e}")

    finally:
        cursor.close()
        conn.close()


def change_permissions(username, action):
    """Grants or removes read permissions for a user."""
    conn = connect_db()
    cursor = conn.cursor()

    try:
        if action == "grant":
            cursor.callproc('GrantReadPermission', (username, 'UserManagementDB'))
            print(f"✅ Granted read permission to user '{username}'.")
        elif action == "remove":
            cursor.callproc('RevokeReadPermission', (username, 'UserManagementDB'))
            print(f"✅ Removed read permission from user '{username}'.")
        
        conn.commit()

    except mysql.connector.Error as e:
        print(f"❌ MySQL Error: {e}")

    finally:
        cursor.close()
        conn.close()

def fetch_admin_log():
    """Fetches and displays the admin log history in a formatted JSON structure."""
    conn = connect_db()
    cursor = conn.cursor(dictionary=True)

    try:
        cursor.execute("SELECT action, performed_by, timestamp FROM admin_log ORDER BY timestamp DESC")
        logs = cursor.fetchall()

        if logs:
            print("\n🔹 Admin Log Entries:")
            for log in logs:
                action_json = json.loads(log["action"])  # Convert JSON string to Python dictionary
                formatted_json = json.dumps(action_json, indent=4)  # Pretty-print JSON
                
                print(f"\n🕒 Timestamp: {log['timestamp']}")
                print(f"👤 Performed by: {log['performed_by']}")
                print(f"📜 Action:\n{formatted_json}")
                print("-" * 50)  # Separator between log entries
        else:
            print("\n📭 No log entries found.")

    except mysql.connector.Error as e:
        print(f"❌ Database Error: {e}")

    finally:
        cursor.close()
        conn.close()

def main():
    """Main menu for user management system."""
    while True:
        print("\n🔹 User Management System 🔹")
        print("1️⃣ Create User")
        print("2️⃣ Change Password")
        print("3️⃣ Show User Permissions")  # 👈 New option
        print("4️⃣ Grant Read Permission")
        print("5️⃣ Remove Read Permission")
        print("6️⃣ Show Admin Log")
        print("7️⃣ Exit")
        choice = input("Choose an option: ")

        if choice == "1":
            username = input("Enter username: ")
            password = input("Enter password: ")
            create_or_manage_user(username, password, "create")
        elif choice == "2":
            username = input("Enter username: ")
            password = input("Enter new password: ")
            create_or_manage_user(username, password, "password")
        elif choice == "3":  # 👈 New option for showing permissions
            username = input("Enter username to check permissions: ")
            show_user_permissions(username)
        elif choice == "4":
            username = input("Enter username to grant read permission: ")
            change_permissions(username, "grant")
        elif choice == "5":
            username = input("Enter username to remove read permission: ")
            change_permissions(username, "remove")
        elif choice == "6":
            fetch_admin_log()
        elif choice == "7":
            print("👋 Exiting...")
            break
        else:
            print("❌ Invalid option. Try again.")

if __name__ == "__main__":
    main()
